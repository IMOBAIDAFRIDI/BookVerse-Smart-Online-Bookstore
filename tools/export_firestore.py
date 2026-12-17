#!/usr/bin/env python3
"""Exports the demo catalogue collections of Firestore to JSON (database backup).
Personal user data (users, orders, payments) is intentionally NOT exported.
  python tools/export_firestore.py --project P --token T --out database/firestore_backup.json"""
import argparse, json, urllib.request
COLLECTIONS = ["books", "categories", "coupons", "banners", "flashSales", "settings", "emailTemplates", "counters"]
def dec(v):
    t, x = next(iter(v.items()))
    if t == "mapValue": return {k: dec(y) for k, y in x.get("fields", {}).items()}
    if t == "arrayValue": return [dec(y) for y in x.get("values", [])]
    if t == "integerValue": return int(x)
    if t == "nullValue": return None
    return x
ap = argparse.ArgumentParser(); ap.add_argument("--project"); ap.add_argument("--token"); ap.add_argument("--out"); a = ap.parse_args()
base = f"https://firestore.googleapis.com/v1/projects/{a.project}/databases/(default)/documents"
out = {}
for c in COLLECTIONS:
    docs, tok = {}, ""
    while True:
        r = json.load(urllib.request.urlopen(urllib.request.Request(f"{base}/{c}?pageSize=300&pageToken={tok}", headers={"Authorization": f"Bearer {a.token}"})))
        for d in r.get("documents", []): docs[d["name"].rsplit("/", 1)[1]] = {k: dec(v) for k, v in d.get("fields", {}).items()}
        tok = r.get("nextPageToken")
        if not tok: break
    out[c] = docs; print(c, len(docs))
json.dump(out, open(a.out, "w"), indent=1, ensure_ascii=False)
