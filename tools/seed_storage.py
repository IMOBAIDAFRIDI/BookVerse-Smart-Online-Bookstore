#!/usr/bin/env python3
"""
Generates and uploads BookVerse demonstration PDFs to Supabase Storage.

* book-pdfs/<book_id>.pdf          – PRIVATE "full" demo edition (20 pages,
                                     table of contents/outline, chapters)
* samples/<book_id>-sample.pdf     – PUBLIC 3-page free sample

The files are clearly labelled "BookVerse demonstration file – not the
publisher's edition" so no copyrighted text is distributed.

Usage:
  pip install reportlab requests
  export SUPABASE_URL=https://<ref>.supabase.co
  export SUPABASE_SERVICE_ROLE_KEY=...      # never commit this
  python tools/seed_storage.py                 # all books
  python tools/seed_storage.py --dry-run       # generate locally only (./build/pdfs)
"""
import argparse, io, os, sys, textwrap
from reportlab.lib.pagesizes import A5
from reportlab.lib.colors import HexColor
from reportlab.pdfgen import canvas

PURPLE, NAVY, AMBER = HexColor("#7C3AED"), HexColor("#101828"), HexColor("#FBBF24")
LOREM = ("This page is part of a demonstration file generated for the BookVerse academic project. "
         "It exists so that the secure PDF library, reader, bookmarks, search, reading-progress tracking "
         "and night/sepia modes can be demonstrated without distributing copyrighted text. ")

def make_pdf(title: str, author: str, pages: int, sample: bool) -> bytes:
    buf = io.BytesIO()
    c = canvas.Canvas(buf, pagesize=A5)
    w, h = A5
    c.setTitle(f"{title} – BookVerse demo"); c.setAuthor(author)
    # cover
    c.setFillColor(NAVY); c.rect(0, 0, w, h, fill=1, stroke=0)
    c.setFillColor(PURPLE); c.rect(0, h * 0.35, w, 6, fill=1, stroke=0)
    c.setFillColor(HexColor("#FFFFFF")); c.setFont("Times-Bold", 22)
    for i, line in enumerate(textwrap.wrap(title, 22)[:4]):
        c.drawString(32, h - 120 - i * 28, line)
    c.setFont("Helvetica", 12); c.setFillColor(AMBER); c.drawString(32, h - 250, author)
    c.setFont("Helvetica", 8); c.setFillColor(HexColor("#D0D5DD"))
    c.drawString(32, 40, "BookVerse demonstration file – not the publisher's edition")
    c.drawString(32, 28, "FREE SAMPLE" if sample else "Licensed to the purchasing BookVerse account")
    c.bookmarkPage("cover"); c.addOutlineEntry("Cover", "cover", level=0)
    c.showPage()
    chapters = 1 if sample else 5
    per = max(1, (pages - 1) // chapters)
    page_no = 2
    for ch in range(1, chapters + 1):
        for p in range(per):
            key = f"p{page_no}"
            c.bookmarkPage(key)
            if p == 0:
                c.addOutlineEntry(f"Chapter {ch}", key, level=0)
                c.setFont("Times-Bold", 18); c.setFillColor(PURPLE); c.drawString(36, h - 70, f"Chapter {ch}")
                y = h - 110
            else:
                y = h - 60
            c.setFont("Times-Roman", 10.5); c.setFillColor(NAVY)
            text = (f"{title} – page {page_no}. " + LOREM * 4)
            for line in textwrap.wrap(text, 62):
                if y < 60: break
                c.drawString(36, y, line); y -= 15
            c.setFont("Helvetica", 8); c.setFillColor(HexColor("#98A2B3"))
            c.drawCentredString(w / 2, 24, f"{page_no}")
            c.showPage(); page_no += 1
    c.save()
    return buf.getvalue()

def books_from_seed(path: str):
    import re
    rows = []
    pat = re.compile(r"insert into books\(id,title,.*?values \('([0-9a-f-]{36})','((?:[^']|'')*)'")
    authors = {}
    for line in open(path, encoding="utf-8"):
        m = pat.search(line)
        if m: rows.append([m.group(1), m.group(2).replace("''", "'"), ""])
        a = re.search(r"select '([0-9a-f-]{36})',id,1 from authors where name='((?:[^']|'')*)'", line)
        if a: authors[a.group(1)] = a.group(2).replace("''", "'")
    for r in rows: r[2] = authors.get(r[0], "")
    return rows

def upload(session, url, key, bucket, path, data):
    r = session.post(f"{url}/storage/v1/object/{bucket}/{path}", data=data,
                     headers={"Authorization": f"Bearer {key}", "apikey": key, "Content-Type": "application/pdf", "x-upsert": "true"})
    if r.status_code >= 300: raise RuntimeError(f"{bucket}/{path}: {r.status_code} {r.text[:200]}")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", default=os.path.join(os.path.dirname(__file__), "..", "supabase", "seed", "seed.sql"))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--limit", type=int, default=0)
    a = ap.parse_args()
    books = books_from_seed(a.seed)
    if a.limit: books = books[: a.limit]
    print(f"{len(books)} books")
    if a.dry_run:
        os.makedirs("build/pdfs", exist_ok=True)
        for bid, title, author in books:
            open(f"build/pdfs/{bid}.pdf", "wb").write(make_pdf(title, author, 21, False))
            open(f"build/pdfs/{bid}-sample.pdf", "wb").write(make_pdf(title, author, 3, True))
        print("written to build/pdfs"); return
    import requests
    url, key = os.environ["SUPABASE_URL"].rstrip("/"), os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    s = requests.Session()
    for i, (bid, title, author) in enumerate(books, 1):
        upload(s, url, key, "book-pdfs", f"{bid}.pdf", make_pdf(title, author, 21, False))
        upload(s, url, key, "samples", f"{bid}-sample.pdf", make_pdf(title, author, 3, True))
        print(f"[{i}/{len(books)}] {title}")

if __name__ == "__main__":
    sys.exit(main())
