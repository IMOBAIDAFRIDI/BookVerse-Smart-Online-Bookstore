#!/usr/bin/env python3
"""
Creates the three demonstration accounts through the Supabase Admin API,
assigns roles and adds clearly-labelled demo reviews.

  pip install requests
  export SUPABASE_URL=https://<ref>.supabase.co
  export SUPABASE_SERVICE_ROLE_KEY=...
  python tools/create_demo_accounts.py

Demo credentials (demonstration only – change before any real deployment):
  customer@demo.bookverse.pk   / Demo@Reader2026
"""
import os, random, requests

URL = os.environ["SUPABASE_URL"].rstrip("/")
KEY = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
H = {"Authorization": f"Bearer {KEY}", "apikey": KEY, "Content-Type": "application/json"}

ACCOUNTS = [
    ("customer@demo.bookverse.pk", "Demo@Reader2026", "Ayesha Khan (Demo)", []),
]
REVIEWS = [
    (5, "Worth every rupee", "Clear, practical and well organised. [Demo review]"),
    (4, "Very good read", "Enjoyed it a lot – the PDF reader made it easy to read on my phone. [Demo review]"),
    (5, "Highly recommended", "One of the best books in this category. [Demo review]"),
    (3, "Decent", "Good in parts, a little slow in the middle. [Demo review]"),
]

def rest(method, path, **kw):
    r = requests.request(method, f"{URL}/rest/v1/{path}", headers={**H, "Prefer": "return=representation,resolution=merge-duplicates"}, **kw)
    if r.status_code >= 300: raise RuntimeError(f"{path}: {r.status_code} {r.text[:300]}")
    return r.json() if r.text else None

def user_id(email, password, name):
    r = requests.post(f"{URL}/auth/v1/admin/users", headers=H,
                      json={"email": email, "password": password, "email_confirm": True, "user_metadata": {"full_name": name}})
    if r.status_code < 300: return r.json()["id"]
    users = requests.get(f"{URL}/auth/v1/admin/users?per_page=1000", headers=H).json()["users"]
    return next(u["id"] for u in users if u["email"] == email)

roles = {r["name"]: r["id"] for r in rest("GET", "roles?select=id,name")}
ids = {}
for email, pw, name, extra in ACCOUNTS:
    uid = user_id(email, pw, name)
    ids[email] = uid
    for role in extra:
        rest("POST", "user_roles?on_conflict=user_id,role_id", json={"user_id": uid, "role_id": roles[role]})
    print("ok", email)

books = rest("GET", "book_catalog?select=id&order=popularity.desc&limit=40")
random.seed(7)
for b in books:
    for email in (ACCOUNTS[0][0], ACCOUNTS[1][0]):
        rating, title, body = random.choice(REVIEWS)
        rest("POST", "reviews?on_conflict=book_id,user_id",
             json={"book_id": b["id"], "user_id": ids[email], "rating": rating, "title": title, "body": body, "is_demo": True})
print(f"demo reviews added to {len(books)} books")
