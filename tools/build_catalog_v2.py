#!/usr/bin/env python3
"""Builds the full BookVerse catalogue from catalog_plan.json: downloads real books, typesets
Gutenberg texts into PDFs, takes real covers, cuts free samples, uploads everything to Firebase
Storage and writes Firestore. Safe to re-run (everything is cached / idempotent).
  python tools/build_catalog_v2.py WORKDIR PROJECT [--firestore-only]"""
import datetime as dt, hashlib, json, os, re, subprocess, sys, time, urllib.parse, urllib.request, uuid
from concurrent.futures import ThreadPoolExecutor, ProcessPoolExecutor, as_completed
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seed_firestore import enc

W, PROJECT = sys.argv[1], sys.argv[2]
BUCKET = f"{PROJECT}.firebasestorage.app"
NS = uuid.UUID("6f1c2b0e-4b1a-4c55-9a77-b00c5e7e5001")
UA = {"User-Agent": "BookVerse-academic-catalog/1.0 (student project)"}
os.makedirs(f"{W}/files", exist_ok=True)

_tok = [None, 0]
def token():
    if time.time() - _tok[1] > 1500:
        _tok[0] = subprocess.run(["/tmp/gtoken.sh"], capture_output=True, text=True).stdout.strip(); _tok[1] = time.time()
    return _tok[0]

def get(url, dest, tries=4):
    if os.path.exists(dest) and os.path.getsize(dest) > 500: return dest
    for i in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300) as r, open(dest + ".part", "wb") as f:
                while (c := r.read(1 << 20)): f.write(c)
            os.replace(dest + ".part", dest); return dest
        except urllib.error.HTTPError as e:
            if e.code == 404: raise RuntimeError(f"404 {url}")
            time.sleep(3 * (i + 1))
        except Exception:
            time.sleep(3 * (i + 1))
    raise RuntimeError("download failed " + url)

# ------------------------------------------------------------------ fast typesetter
def typeset(txt_path, pdf_path, title, authors):
    from reportlab.pdfgen import canvas
    from reportlab.lib.pagesizes import A5
    from reportlab.lib.colors import HexColor
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    D = "/usr/share/fonts/truetype/dejavu/"
    for n, f in (("Serif", "DejaVuSerif.ttf"), ("SerifB", "DejaVuSerif-Bold.ttf"), ("SerifI", "DejaVuSerif-Italic.ttf"), ("Sans", "DejaVuSans.ttf")):
        try: pdfmetrics.getFont(n)
        except KeyError: pdfmetrics.registerFont(TTFont(n, D + f))
    raw = open(txt_path, encoding="utf-8-sig", errors="replace").read().replace("\r\n", "\n")
    m1 = re.search(r"\*\*\* ?START OF (THE|THIS) PROJECT GUTENBERG EBOOK[^\n]*\n", raw)
    m2 = re.search(r"\*\*\* ?END OF (THE|THIS) PROJECT GUTENBERG EBOOK", raw)
    body = raw[m1.end() if m1 else 0: m2.start() if m2 else len(raw)].strip("\n")
    body = re.sub(r"_([^_\n]{1,200})_", r"\1", body)
    paras = [p for p in re.split(r"\n[ \t]*\n", body) if p.strip()]
    head = re.compile(r"^(CHAPTER|Chapter|BOOK|Book|PART|Part|STAVE|Stave|ACT|Act|SCENE|LETTER|Letter|ADVENTURE|CANTO|Canto|[IVXLC]+\.)\b.{0,80}$|^[IVXLC]+\.?$")
    w, h = A5; L, R, T, B = 40, 40, 48, 46
    fs, ld = 10.2, 14.2
    c = canvas.Canvas(pdf_path, pagesize=A5, pageCompression=1)
    c.setTitle(title); c.setAuthor(", ".join(authors)); c.setCreator("BookVerse (from Project Gutenberg public-domain text)")
    # cover page
    c.setFillColor(HexColor("#101828")); c.rect(0, 0, w, h, fill=1, stroke=0)
    c.setFillColor(HexColor("#7C3AED")); c.rect(0, h * 0.42, w, 5, fill=1, stroke=0)
    c.setFillColor(HexColor("#FFFFFF"))
    y = h - 130
    words, line, lines = title.split(), "", []
    for wd in words:
        t = (line + " " + wd).strip()
        if pdfmetrics.stringWidth(t, "SerifB", 22) > w - 2 * L and line: lines.append(line); line = wd
        else: line = t
    lines.append(line)
    c.setFont("SerifB", 22)
    for ln in lines[:5]: c.drawString(L, y, ln); y -= 28
    c.setFillColor(HexColor("#FBBF24")); c.setFont("Sans", 12); c.drawString(L, h * 0.42 - 30, ", ".join(authors)[:60])
    c.setFillColor(HexColor("#CBD5E1")); c.setFont("Sans", 7.5)
    c.drawString(L, 40, "BookVerse edition · typeset from the public-domain text of Project Gutenberg (gutenberg.org)")
    c.showPage()
    page = [1]; ypos = [h - T]
    cache = {}
    def sw(s, font):
        k = (s, font)
        if k not in cache: cache[k] = pdfmetrics.stringWidth(s, font, fs)
        return cache[k]
    space = pdfmetrics.stringWidth(" ", "Serif", fs)
    def newpage():
        c.setFont("SerifI", 7.5); c.setFillColor(HexColor("#667085"))
        c.drawCentredString(w / 2, 24, f"{title[:60]}  ·  {page[0]}")
        c.showPage(); page[0] += 1; ypos[0] = h - T
    def need(dy):
        if ypos[0] - dy < B: newpage()
    maxw = w - L - R
    nhead = 0
    for p in paras:
        raw_lines = p.split("\n")
        txt = " ".join(x.strip() for x in raw_lines)
        if len(txt) < 80 and head.match(txt.strip()):
            nhead += 1
            if ypos[0] < h - T - 60: newpage()
            need(40); c.setFillColor(HexColor("#101828")); c.setFont("SerifB", 13.5)
            c.drawString(L, ypos[0] - 4, txt.strip()[:70])
            key = f"h{nhead}"; c.bookmarkPage(key); c.addOutlineEntry(txt.strip()[:60], key, level=0)
            ypos[0] -= 30; continue
        verse = len(raw_lines) > 1 and max(len(x) for x in raw_lines) < 62 and sum(1 for x in raw_lines if x.startswith(" ")) >= 1
        c.setFillColor(HexColor("#111111"))
        chunks = [x.rstrip() for x in raw_lines] if verse else [txt]
        for chunk in chunks:
            indent = (len(chunk) - len(chunk.lstrip())) * 2.2 if verse else 12
            ws = chunk.split()
            cur, cw, first = [], 0, True
            def flush(words, ind):
                need(ld); c.setFont("Serif", fs); c.drawString(L + ind, ypos[0], " ".join(words)); ypos[0] -= ld
            for wd in ws:
                wl = sw(wd, "Serif")
                ind = indent if first else (indent + 14 if verse else 0)
                if cur and cw + space + wl > maxw - ind:
                    flush(cur, ind); first = False; cur, cw = [wd], wl
                else:
                    cw = cw + (space if cur else 0) + wl; cur.append(wd)
            if cur: flush(cur, indent if first else (indent + 14 if verse else 0))
        ypos[0] -= ld * 0.35
    newpage(); c.save()
    return page[0]

def book_id(title): return str(uuid.uuid5(NS, title))

def prepare(b):
    """download + build pdf/sample/cover. Returns dict with paths."""
    from pypdf import PdfReader, PdfWriter
    bid = b.get("id") or book_id(b["title"] if b["src"] == "pdf" else f"gutenberg-{b['gid']}")
    f = f"{W}/files/{bid}"
    pdf, sample, cover = f + ".pdf", f + "-sample.pdf", f + "-cover.jpg"
    old = f"{W}/{book_id(b['title'])}.pdf"  # first build cache
    if b["src"] == "pdf":
        if os.path.exists(old) and not os.path.exists(pdf): os.link(old, pdf)
        get(b["url"], pdf)
    elif not os.path.exists(pdf):
        try:
            txt = get(b["url"], f + ".txt")
            typeset(txt, pdf, b["title"], b["authors"])
        except RuntimeError as e:
            if "404" not in str(e): raise
            # mathematical works are published by Gutenberg as LaTeX-typeset PDFs
            get(f"https://www.gutenberg.org/files/{b['gid']}/{b['gid']}-pdf.pdf", pdf)
    r = PdfReader(pdf, strict=False); pages = len(r.pages)
    if not os.path.exists(sample):
        w = PdfWriter()
        for i in range(min(pages, 12 if pages > 80 else 5 if pages > 12 else 2)): w.add_page(r.pages[i])
        w.add_metadata({"/Title": f"{b['title']} – free sample (BookVerse)"}); w.write(sample)
    if not os.path.exists(cover):
        got = False
        if b["src"] == "gutenberg":
            try: get(f"https://www.gutenberg.org/cache/epub/{b['gid']}/pg{b['gid']}.cover.medium.jpg", cover, tries=2); got = os.path.getsize(cover) > 3000
            except Exception: got = False
        if not got:
            if os.path.exists(cover): os.remove(cover)
            subprocess.run(["pdftoppm", "-jpeg", "-jpegopt", "quality=82", "-f", "1", "-l", "1", "-scale-to-x", "500", "-scale-to-y", "-1", "-singlefile", pdf, cover[:-4]], check=True, capture_output=True)
    return dict(b, id=bid, pdf=pdf, sample=sample, cover=cover, pages=pages, size=os.path.getsize(pdf))

def upload_one(r):
    mark = r["pdf"] + ".uploaded"
    if os.path.exists(mark): return
    for path, local, ct in ((f"book-pdfs/{r['id']}.pdf", r["pdf"], "application/pdf"), (f"samples/{r['id']}.pdf", r["sample"], "application/pdf"), (f"covers/{r['id']}.jpg", r["cover"], "image/jpeg")):
        u = f"https://storage.googleapis.com/upload/storage/v1/b/{BUCKET}/o?uploadType=media&name={urllib.parse.quote(path, safe='')}"
        for i in range(4):
            try:
                with open(local, "rb") as fh:
                    urllib.request.urlopen(urllib.request.Request(u, data=fh.read(), headers={"Authorization": f"Bearer {token()}", "Content-Type": ct}, method="POST"), timeout=900).read()
                break
            except Exception as e:
                if i == 3: raise
                time.sleep(5)
    open(mark, "w").write("ok")

def main():
    plan = json.load(open(f"{W}/catalog_plan.json"))
    items = plan["pdfs"] + plan["gutenberg"]
    done_path = f"{W}/built_v2.json"
    done = {d["id"]: d for d in json.load(open(done_path))} if os.path.exists(done_path) else {}
    if "--firestore-only" not in sys.argv:
        todo = [b for b in items if (b.get("id") or book_id(b["title"] if b["src"] == "pdf" else f"gutenberg-{b['gid']}")) not in done]
        print("to build:", len(todo), flush=True)
        n = 0
        with ProcessPoolExecutor(2) as px, ThreadPoolExecutor(4) as tx:
            futs = {px.submit(prepare, b): b for b in todo}
            ups = []
            for fu in as_completed(futs):
                b = futs[fu]
                try:
                    r = fu.result(); done[r["id"]] = r; ups.append(tx.submit(upload_one, r)); n += 1
                    if n % 10 == 0:
                        json.dump(list(done.values()), open(done_path, "w")); print(f"[{time.strftime('%H:%M:%S')}] built {n}/{len(todo)}", flush=True)
                except Exception as e:
                    print("FAIL", b["title"][:60], str(e)[:120], flush=True)
            for u in ups:
                try: u.result()
                except Exception as e: print("UPLOAD FAIL", repr(e)[:120], flush=True)
        json.dump(list(done.values()), open(done_path, "w"))
        # make sure everything is uploaded
        with ThreadPoolExecutor(4) as tx: list(tx.map(upload_one, done.values()))
    write_firestore(plan, list(done.values()))

def write_firestore(plan, done):
    now = dt.datetime.now(dt.timezone.utc)
    base = f"projects/{PROJECT}/databases/(default)/documents"
    def rest(url, body=None, method="GET"):
        return json.load(urllib.request.urlopen(urllib.request.Request(url, data=json.dumps(body).encode() if body is not None else None,
               headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"}, method=method)))
    sec = {s["slug"]: s for s in plan["sections"]}
    rank = {}
    for b in plan["pdfs"] + plan["gutenberg"]:
        k = b["title"] if b["src"] == "pdf" else f"g{b['gid']}"
        rank[k] = b.get("rank", {})
    for r in done:
        r["rank"] = rank.get(r["title"] if r["src"] == "pdf" else f"g{r['gid']}", {})
    ICON = {"horror": "Dracula", "mystery-suspense": "The Adventures of Sherlock Holmes", "adventure": "Treasure Island", "romance": "Pride and Prejudice",
            "classic-novels": "Moby Dick", "childrens-books": "Alice's Adventures in Wonderland", "short-stories": "Dubliners", "poetry": "Leaves of Grass",
            "drama-plays": "Hamlet", "william-shakespeare": "Hamlet", "christopher-marlowe": "The Tragical History of Doctor Faustus",
            "charles-dickens": "A Tale of Two Cities", "arthur-conan-doyle": "The Hound of the Baskervilles", "edgar-allan-poe": "The Raven",
            "h-g-wells": "The War of the Worlds", "mark-twain": "Adventures of Huckleberry Finn", "rudyard-kipling": "The Jungle Book",
            "history": "The History of the Decline and Fall", "philosophy-psychology": "The Republic", "science": "On the Origin of Species",
            "business-economics": "An Inquiry into the Nature and Causes", "mathematics": "Calculus Volume 1", "electrical-engineering": "Lessons in Electric Circuits",
            "programming": "Java Notes for Professionals", "science-fiction-fantasy": "The War of the Worlds"}
    TAG = {"programming": "HTML, CSS, JavaScript, Java, Python, C++, SQL, Android", "electrical-engineering": "Circuits, electronics, power & digital",
           "mathematics": "Calculus, algebra, geometry, statistics", "science": "Physics, biology, geology, evolution",
           "business-economics": "Finance, economics, marketing, management", "philosophy-psychology": "Great thinkers, mind and society",
           "history": "Empires, wars, people and nations", "horror": "Vampires, ghosts and gothic terror", "mystery-suspense": "Detectives, crime and thrillers",
           "adventure": "Pirates, journeys and daring quests", "romance": "Love stories that changed literature", "science-fiction-fantasy": "Time travel, aliens and other worlds",
           "classic-novels": "The greatest novels ever written", "short-stories": "Brilliant tales in a single sitting", "childrens-books": "Timeless stories for young readers",
           "poetry": "Sonnets, odes and epic verse", "drama-plays": "Tragedies, comedies and the stage", "william-shakespeare": "Plays, sonnets and poems",
           "christopher-marlowe": "Doctor Faustus and Elizabethan drama", "charles-dickens": "Victorian London's greatest storyteller",
           "arthur-conan-doyle": "Sherlock Holmes and beyond", "edgar-allan-poe": "Master of the macabre", "h-g-wells": "Father of science fiction",
           "mark-twain": "America's great humorist", "rudyard-kipling": "The Jungle Book and tales of empire"}
    new_ids = {d["id"] for d in done}
    writes = []
    for col, field, val in (("books", "is_archived", True), ("categories", "is_active", False)):
        tk = ""
        while True:
            r = rest(f"https://firestore.googleapis.com/v1/{base}/{col}?pageSize=300&pageToken={tk}&mask.fieldPaths=title")
            for d in r.get("documents", []):
                i = d["name"].rsplit("/", 1)[1]
                if (col == "books" and i not in new_ids) or (col == "categories" and i not in sec):
                    writes.append({"update": {"name": d["name"], "fields": {field: enc(val)}}, "updateMask": {"fieldPaths": [field]}})
            tk = r.get("nextPageToken")
            if not tk: break
    cover_url = lambda i: f"https://firebasestorage.googleapis.com/v0/b/{BUCKET}/o/{urllib.parse.quote('covers/' + i + '.jpg', safe='')}?alt=media"
    members = {s: [] for s in sec}
    for r in done:
        for s in r["sections"]:
            if s in members: members[s].append(r)
    for i, (slug, s) in enumerate(sec.items()):
        ms = sorted(members[slug], key=lambda r: r["rank"].get(slug, 999))
        pref = [r for r in ms if r["title"].lower().startswith(ICON.get(slug, "\0").lower())]
        rep = (pref or ms or [None])[0]
        writes.append({"update": {"name": f"{base}/categories/{slug}", "fields": {k: enc(v) for k, v in dict(
            name=s["name"], slug=slug, kind=s["kind"], icon=s["icon"], color_hex=s["color"], sort_order=i, is_active=True,
            book_count=len(members[slug]), cover_url=cover_url(rep["id"]) if rep else None, cover_title=rep["title"] if rep else None,
            cover_urls=[cover_url(x["id"]) for x in ([rep] + [m for m in ms if m is not rep])[:3]] if rep else [],
            tagline=TAG.get(slug, "")).items()}}})
    DISC = [0, 10, 15, 20, 25, 30, 35, 40, 50]
    tech = {"programming", "electrical-engineering", "mathematics", "science"}
    for r in done:
        hv = int(hashlib.sha256(r["title"].encode()).hexdigest(), 16)
        is_tech = any(s in tech for s in r["sections"])
        orig = (2200 if is_tech else 1200) + (hv % 25) * 100 + min(r["pages"], 1500) // 100 * 120
        disc = DISC[hv % len(DISC)]
        sell = max(200, round(orig * (100 - disc) / 100 / 10) * 10)
        names = [sec[s]["name"] for s in r["sections"] if s in sec]
        lic = "public domain (Project Gutenberg text, typeset by BookVerse)" if r["src"] == "gutenberg" else f"{r['license']} licence – {r['credit']}"
        desc = (f"{r['title']} by {', '.join(r['authors'])} – the complete {r['pages']}-page book, found in {', '.join(names)}. "
                f"Licence: {lic}. Order the printed hard copy for delivery across Pakistan, or read the PDF instantly at exactly half the price. "
                "Prices are demo prices for an academic project.")
        doc = dict(title=r["title"], title_lower=r["title"].lower(), subtitle=None, description=desc, isbn13=None, authors=r["authors"],
                   publisher=r.get("publisher"), publication_year=r.get("year") if (r.get("year") or 0) > 0 else None, pages=r["pages"], language="English",
                   cover_url=cover_url(r["id"]), categories=names, category_slugs=[s for s in r["sections"] if s in sec],
                   hard_selling_price=float(sell), hard_original_price=float(orig), pdf_selling_price=sell / 2, pdf_original_price=orig / 2,
                   discount_percent=float(round((orig - sell) / orig * 100, 2)), price_status="demo", pdf_reference_confirmed=True,
                   original_price_source="DEMO DATA – illustrative price for the academic demonstration, not a retail price",
                   original_price_verified_at=now.isoformat(), hard_available=True, pdf_available=True,
                   pdf_rights="public_domain" if r["src"] == "gutenberg" else "open_license", license=r["license"], license_credit=r["credit"],
                   source_url=r["url"], stock=8 + hv % 60, low_stock_threshold=5, is_featured=min(r["rank"].values() or [99]) <= 3, ai_summary_allowed=True,
                   is_archived=False, is_demo=False, popularity=max(1, 1000 - 18 * min(r["rank"].values() or [50])) - hv % 7, rating=0.0, review_count=0, has_sample=True,
                   pdf_path=f"book-pdfs/{r['id']}.pdf", sample_path=f"samples/{r['id']}.pdf", file_size=r["size"],
                   slug=re.sub(r"[^a-z0-9]+", "-", r["title"].lower()).strip("-")[:60] + "-" + r["id"][:6],
                   created_at=(now - dt.timedelta(minutes=hv % 9000)).isoformat(), updated_at=now.isoformat())
        writes.append({"update": {"name": f"{base}/books/{r['id']}", "fields": {k: enc(v) for k, v in doc.items()}}})
    picks = sorted(done, key=lambda r: int(hashlib.sha256(r["title"].encode()).hexdigest(), 16) % 997)[:10]
    writes.append({"update": {"name": f"{base}/flashSales/midnight", "fields": {k: enc(v) for k, v in dict(title="Midnight Flash Sale", is_active=True,
        starts_at=(now - dt.timedelta(hours=1)).isoformat(), ends_at=(now + dt.timedelta(days=3)).isoformat(), book_ids=[r["id"] for r in picks]).items()}}})
    errs = 0
    for i in range(0, len(writes), 300):
        res = rest(f"https://firestore.googleapis.com/v1/{base}:batchWrite", {"writes": writes[i:i + 300]}, "POST")
        errs += len([s for s in res.get("status", []) if s.get("code")])
    print("firestore: books", len(done), "sections", len(sec), "errors", errs, flush=True)

if __name__ == "__main__": main()
