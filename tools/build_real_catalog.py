#!/usr/bin/env python3
"""Downloads the real open-licensed books, typesets Project Gutenberg texts as PDFs, extracts covers
(page 1) and free samples (first pages), uploads to Firebase Storage and writes Firestore documents.
  python tools/build_real_catalog.py --project P --token T --work /path/to/cache"""
import argparse, datetime as dt, hashlib, io, json, os, re, subprocess, sys, urllib.parse, urllib.request, uuid
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from real_catalog import BOOKS, SECTIONS
from seed_firestore import enc
from pypdf import PdfReader, PdfWriter

NS = uuid.UUID("6f1c2b0e-4b1a-4c55-9a77-b00c5e7e5001")
DISC = [0, 10, 15, 20, 25, 30, 35, 40, 50]
UA = {"User-Agent": "BookVerse-academic-catalog/1.0"}

def get(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 1000: return dest
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=600) as r, open(dest + ".part", "wb") as f:
        while True:
            c = r.read(1 << 20)
            if not c: break
            f.write(c)
    os.replace(dest + ".part", dest); return dest

def typeset_gutenberg(txt_path, pdf_path, b):
    from reportlab.lib.pagesizes import A5
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib.colors import HexColor
    from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak
    from reportlab.lib.enums import TA_JUSTIFY, TA_CENTER
    from xml.sax.saxutils import escape
    raw = open(txt_path, encoding="utf-8-sig", errors="replace").read().replace("\r\n", "\n")
    m1 = re.search(r"\*\*\* ?START OF (THE|THIS) PROJECT GUTENBERG EBOOK[^\n]*\n", raw)
    m2 = re.search(r"\*\*\* ?END OF (THE|THIS) PROJECT GUTENBERG EBOOK", raw)
    body = raw[m1.end() if m1 else 0: m2.start() if m2 else len(raw)].strip()
    blocks = [re.sub(r"\s*\n\s*", " ", p).strip() for p in re.split(r"\n\s*\n", body)]
    blocks = [p for p in blocks if p]
    head = re.compile(r"^(CHAPTER|Chapter|BOOK|Book|PART|Part|STAVE|ACT|LETTER|Letter|ADVENTURE|[IVXLC]+\.)\b[^a-z]{0,80}$|^[IVXLC]+\.?$|^(CHAPTER|Chapter) [\w\-\.]+.{0,80}$")
    st_body = ParagraphStyle("b", fontName="Times-Roman", fontSize=10.5, leading=14.5, alignment=TA_JUSTIFY, firstLineIndent=12, spaceAfter=4)
    st_head = ParagraphStyle("h", fontName="Times-Bold", fontSize=15, leading=19, spaceBefore=6, spaceAfter=12, textColor=HexColor("#101828"))
    st_t = ParagraphStyle("t", fontName="Times-Bold", fontSize=26, leading=31, alignment=TA_CENTER, textColor=HexColor("#FFFFFF"))
    st_a = ParagraphStyle("a", fontName="Helvetica", fontSize=13, alignment=TA_CENTER, textColor=HexColor("#FBBF24"))
    st_c = ParagraphStyle("c", fontName="Helvetica", fontSize=8, leading=11, alignment=TA_CENTER, textColor=HexColor("#CBD5E1"))
    story = [Spacer(1, 120), Paragraph(escape(b["title"]), st_t), Spacer(1, 18), Paragraph(escape(", ".join(b["authors"])), st_a), Spacer(1, 190),
             Paragraph("BookVerse edition typeset from the public-domain text of Project Gutenberg (www.gutenberg.org).", st_c), PageBreak()]
    n = 0
    for p in blocks:
        if len(p) < 90 and head.match(p):
            n += 1
            if n > 1: story.append(PageBreak())
            hp = Paragraph(escape(p), st_head); hp._bookmarkName = f"h{n}"; story.append(hp)
        else:
            story.append(Paragraph(escape(p), st_body))
    class Doc(SimpleDocTemplate):
        def afterFlowable(self, f):
            if getattr(f, "_bookmarkName", None):
                self.canv.bookmarkPage(f._bookmarkName); self.canv.addOutlineEntry(f.getPlainText()[:60], f._bookmarkName, level=0)
    def first(c, d):
        c.saveState(); c.setFillColor(HexColor("#101828")); c.rect(0, 0, A5[0], A5[1], fill=1, stroke=0)
        c.setFillColor(HexColor("#7C3AED")); c.rect(0, A5[1] * 0.42, A5[0], 5, fill=1, stroke=0); c.restoreState()
    def later(c, d):
        c.saveState(); c.setFont("Times-Italic", 8); c.setFillColor(HexColor("#667085"))
        c.drawCentredString(A5[0] / 2, 22, f"{b['title']}  ·  {d.page}"); c.restoreState()
    Doc(pdf_path, pagesize=A5, leftMargin=42, rightMargin=42, topMargin=46, bottomMargin=44, title=b["title"], author=", ".join(b["authors"])).build(story, onFirstPage=first, onLaterPages=later)

def process(b, work):
    bid = str(uuid.uuid5(NS, b["title"]))
    pdf = os.path.join(work, bid + ".pdf")
    if b["src"] == "gutenberg":
        txt = get(b["url"], os.path.join(work, f"pg{b['gid']}.txt"))
        if not os.path.exists(pdf): typeset_gutenberg(txt, pdf, b)
    else:
        get(b["url"], pdf)
    r = PdfReader(pdf, strict=False)
    pages = len(r.pages)
    sample = os.path.join(work, bid + "-sample.pdf")
    if not os.path.exists(sample):
        w = PdfWriter()
        for i in range(min(pages, 12 if pages > 60 else 4)): w.add_page(r.pages[i])
        w.add_metadata({"/Title": f"{b['title']} – free sample (BookVerse)"}); w.write(sample)
    cover = os.path.join(work, bid + "-cover.jpg")
    if not os.path.exists(cover):
        subprocess.run(["pdftoppm", "-jpeg", "-jpegopt", "quality=85", "-f", "1", "-l", "1", "-scale-to-x", "600", "-scale-to-y", "-1", "-singlefile", pdf, cover[:-4]], check=True)
    return dict(b, id=bid, pdf=pdf, sample=sample, cover=cover, pages=pages, size=os.path.getsize(pdf))

def upload(bucket, token, path, local, ctype):
    u = f"https://storage.googleapis.com/upload/storage/v1/b/{bucket}/o?uploadType=media&name={urllib.parse.quote(path, safe='')}"
    with open(local, "rb") as f:
        urllib.request.urlopen(urllib.request.Request(u, data=f.read(), headers={"Authorization": f"Bearer {token}", "Content-Type": ctype}, method="POST"), timeout=900).read()

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--project"); ap.add_argument("--token"); ap.add_argument("--work"); ap.add_argument("--skip-upload", action="store_true")
    a = ap.parse_args(); os.makedirs(a.work, exist_ok=True)
    bucket = f"{a.project}.firebasestorage.app"
    done = []
    def safe(b):
        try:
            r = process(b, a.work); print("ok", r["pages"], "p", r["size"] >> 20, "MB", r["title"], flush=True); return r
        except Exception as e:
            print("FAIL", b["title"], e, flush=True); return None
    with ThreadPoolExecutor(3) as ex: done = [r for r in ex.map(safe, BOOKS) if r]
    json.dump(done, open(os.path.join(a.work, "built.json"), "w"), indent=1)
    if a.skip_upload: return
    tok = a.token
    def up(r):
        upload(bucket, tok, f"book-pdfs/{r['id']}.pdf", r["pdf"], "application/pdf")
        upload(bucket, tok, f"samples/{r['id']}.pdf", r["sample"], "application/pdf")
        upload(bucket, tok, f"covers/{r['id']}.jpg", r["cover"], "image/jpeg")
        print("uploaded", r["title"], flush=True)
    with ThreadPoolExecutor(4) as ex: list(ex.map(up, done))
    write_firestore(a.project, tok, bucket, done)

def write_firestore(project, token, bucket, done):
    now = dt.datetime.now(dt.timezone.utc)
    base = f"projects/{project}/databases/(default)/documents"
    H = {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}
    def rest(url, body=None, method="GET"):
        return json.load(urllib.request.urlopen(urllib.request.Request(url, data=json.dumps(body).encode() if body is not None else None, headers=H, method=method)))
    # archive all existing books and old categories
    writes, tokp = [], ""
    old_books, old_cats = [], []
    for col, out in (("books", old_books), ("categories", old_cats)):
        tokp = ""
        while True:
            r = rest(f"https://firestore.googleapis.com/v1/{base}/{col}?pageSize=300&pageToken={tokp}&mask.fieldPaths=title")
            out += [d["name"] for d in r.get("documents", [])]; tokp = r.get("nextPageToken")
            if not tokp: break
    new_ids = {r["id"] for r in done}
    for n in old_books:
        if n.rsplit("/", 1)[1] not in new_ids:
            writes.append({"update": {"name": n, "fields": {"is_archived": enc(True), "is_featured": enc(False)}}, "updateMask": {"fieldPaths": ["is_archived", "is_featured"]}})
    sec = {s[0]: s for s in SECTIONS}
    for n in old_cats:
        if n.rsplit("/", 1)[1] not in sec:
            writes.append({"update": {"name": n, "fields": {"is_active": enc(False)}}, "updateMask": {"fieldPaths": ["is_active"]}})
    counts = {}
    for r in done: counts[r["section"]] = counts.get(r["section"], 0) + 1
    for i, (slug, name, icon, color, tag) in enumerate(SECTIONS):
        writes.append({"update": {"name": f"{base}/categories/{slug}", "fields": {k: enc(v) for k, v in dict(name=name, slug=slug, icon=icon, color_hex=color, tagline=tag, sort_order=i, is_active=True, book_count=counts.get(slug, 0)).items()}}})
    for r in done:
        hv = int(hashlib.sha256(r["title"].encode()).hexdigest(), 16)
        tech = r["section"] in ("programming", "web-development", "databases", "mobile-development", "electrical-engineering", "computer-science", "mathematics", "physics-science")
        orig = (2400 if tech else 1400) + (hv % 30) * 100 + (min(r["pages"], 1600) // 100) * 150
        disc = DISC[hv % len(DISC)]
        sell = max(200, round(orig * (100 - disc) / 100 / 10) * 10)
        disc_p = round((orig - sell) / orig * 100, 2)
        name = sec[r["section"]][1]
        cover = f"https://firebasestorage.googleapis.com/v0/b/{bucket}/o/{urllib.parse.quote('covers/' + r['id'] + '.jpg', safe='')}?alt=media"
        yr = r["year"] if r["year"] and r["year"] > 0 else None
        desc = (f"{r['title']} by {', '.join(r['authors'])}"
                + (f" ({yr})" if yr else "") + f" – a real, complete {r['pages']}-page book in our {name} section. "
                + {"gutenberg": "This classic is in the public domain; the BookVerse PDF edition is typeset from the Project Gutenberg text. ",
                   "pdf": f"Distributed under the {r['license']} licence – credit: {r['credit']}. "}[r["src"]]
                + "Order the printed hard copy for home delivery, or read the PDF instantly at exactly half the price. "
                + "Prices are demo prices for an academic project.")
        doc = dict(title=r["title"], title_lower=r["title"].lower(), subtitle=None, description=desc, isbn13=None, authors=r["authors"],
                   publisher=r["publisher"], publication_year=yr, pages=r["pages"], language="English", cover_url=cover,
                   categories=[name], category_slugs=[r["section"]],
                   hard_selling_price=float(sell), hard_original_price=float(orig), pdf_selling_price=sell / 2, pdf_original_price=orig / 2,
                   discount_percent=float(disc_p), price_status="demo", pdf_reference_confirmed=True,
                   original_price_source="DEMO DATA – illustrative price for the academic demonstration, not a retail price",
                   original_price_verified_at=now.isoformat(), hard_available=True, pdf_available=True,
                   pdf_rights="public_domain" if r["src"] == "gutenberg" else "open_license", license=r["license"], license_credit=r["credit"], source_url=r["url"],
                   stock=8 + hv % 60, low_stock_threshold=5, is_featured=hv % 5 == 0, ai_summary_allowed=True, is_archived=False, is_demo=False,
                   popularity=hv % 500, rating=0.0, review_count=0, has_sample=True, pdf_path=f"book-pdfs/{r['id']}.pdf", sample_path=f"samples/{r['id']}.pdf",
                   file_size=r["size"], metadata_source=r["credit"], slug=re.sub(r"[^a-z0-9]+", "-", r["title"].lower()).strip("-")[:60] + "-" + r["id"][:6],
                   created_at=(now - dt.timedelta(minutes=hv % 5000)).isoformat(), updated_at=now.isoformat())
        writes.append({"update": {"name": f"{base}/books/{r['id']}", "fields": {k: enc(v) for k, v in doc.items()}}})
    # flash sale + banners point at real books
    top = sorted(done, key=lambda r: -int(hashlib.sha256(r["title"].encode()).hexdigest(), 16) % 97)[:8]
    writes.append({"update": {"name": f"{base}/flashSales/midnight", "fields": {k: enc(v) for k, v in dict(title="Midnight Flash Sale", is_active=True,
        starts_at=(now - dt.timedelta(hours=1)).isoformat(), ends_at=(now + dt.timedelta(days=3)).isoformat(), book_ids=[r["id"] for r in top]).items()}}})
    for i in range(0, len(writes), 400):
        res = rest(f"https://firestore.googleapis.com/v1/{base}:batchWrite", {"writes": writes[i:i + 400]}, "POST")
        print("batch", len([s for s in res.get("status", []) if s.get("code")]), "errors")
    print("books written:", len(done))

if __name__ == "__main__": main()
