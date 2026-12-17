#!/usr/bin/env python3
"""Restores database/firestore_backup.json into a Firestore project.
  python tools/restore_firestore.py database/firestore_backup.json --project P --token T"""
import argparse, json, os, sys, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seed_firestore import enc
ap = argparse.ArgumentParser(); ap.add_argument("file"); ap.add_argument("--project"); ap.add_argument("--token"); a = ap.parse_args()
data = json.load(open(a.file))
base = f"projects/{a.project}/databases/(default)/documents"
writes = [{"update": {"name": f"{base}/{c}/{i}", "fields": {k: enc(v) for k, v in d.items()}}} for c, docs in data.items() for i, d in docs.items()]
for i in range(0, len(writes), 300):
    req = urllib.request.Request(f"https://firestore.googleapis.com/v1/{base}:batchWrite", data=json.dumps({"writes": writes[i:i + 300]}).encode(),
                                 headers={"Authorization": f"Bearer {a.token}", "Content-Type": "application/json"})
    urllib.request.urlopen(req).read()
print("restored", len(writes), "documents")
