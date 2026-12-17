#!/usr/bin/env python3
"""Generates labelled demo PDFs (no copyrighted text) and uploads them to Firebase Storage:
  book-pdfs/<id>.pdf  private full demo edition (paid, streamed only by pdfFile after ownership check)
  samples/<id>.pdf    public 3-page free sample
Then marks books has_sample=true.  Usage: python tools/seed_firebase_storage.py --project P --token T"""
import argparse, json, sys, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from seed_storage import make_pdf

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--project"); ap.add_argument("--token"); a = ap.parse_args()
    bucket = f"{a.project}.firebasestorage.app"
    H = {"Authorization": f"Bearer {a.token}"}
    base = f"https://firestore.googleapis.com/v1/projects/{a.project}/databases/(default)/documents"
    books, tok = [], ""
    while True:
        r = json.load(urllib.request.urlopen(urllib.request.Request(f"{base}/books?pageSize=300&pageToken={tok}", headers=H)))
        books += r.get("documents", []); tok = r.get("nextPageToken")
        if not tok: break
    def up(path, data):
        u = f"https://storage.googleapis.com/upload/storage/v1/b/{bucket}/o?uploadType=media&name={urllib.parse.quote(path, safe='')}"
        urllib.request.urlopen(urllib.request.Request(u, data=data, headers={**H, "Content-Type": "application/pdf"}, method="POST")).read()
    def one(d):
        f = d["fields"]; bid = d["name"].rsplit("/", 1)[1]
        title = f["title"]["stringValue"]; author = f["authors"]["arrayValue"]["values"][0]["stringValue"]
        up(f"book-pdfs/{bid}.pdf", make_pdf(title, author, 21, False))
        up(f"samples/{bid}.pdf", make_pdf(title, author, 3, True))
        body = json.dumps({"fields": {"has_sample": {"booleanValue": True}, "pdf_path": {"stringValue": f"book-pdfs/{bid}.pdf"}, "sample_path": {"stringValue": f"samples/{bid}.pdf"}}}).encode()
        q = "updateMask.fieldPaths=has_sample&updateMask.fieldPaths=pdf_path&updateMask.fieldPaths=sample_path"
        urllib.request.urlopen(urllib.request.Request(f"{base}/books/{bid}?{q}", data=body, headers={**H, "Content-Type": "application/json"}, method="PATCH")).read()
        return bid
    with ThreadPoolExecutor(8) as ex: n = len(list(ex.map(one, books)))
    print("uploaded", n, "books x 2 PDFs")

if __name__ == "__main__": main()
