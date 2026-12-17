#!/usr/bin/env python3
"""Creates the three demo accounts (verified) in Firebase Auth and their
users/{uid} profiles with roles. Uses an OAuth token of a project owner.
   python tools/create_demo_accounts_firebase.py --project P --api-key WEBKEY --token "$(gcloud auth print-access-token)"
Passwords below are DEMO-ONLY credentials for the academic presentation."""
import argparse, datetime as dt, json, secrets, sys, urllib.request, urllib.error
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from seed_firestore import enc

ACCOUNTS = [("customer@demo.bookverse.pk", "Demo@Reader2026", "Ayesha Khan", ["customer"]),]

def req(url, body, token=None, method="POST"):
    h = {"Content-Type": "application/json"}
    if token: h["Authorization"] = f"Bearer {token}"
    r = urllib.request.Request(url, data=json.dumps(body).encode(), headers=h, method=method)
    try: return json.load(urllib.request.urlopen(r))
    except urllib.error.HTTPError as e: return {"error": json.loads(e.read())}

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--project"); ap.add_argument("--api-key"); ap.add_argument("--token"); a = ap.parse_args()
    now = dt.datetime.now(dt.timezone.utc).isoformat()
    for email, pw, name, roles in ACCOUNTS:
        r = req(f"https://identitytoolkit.googleapis.com/v1/accounts:signUp?key={a.api_key}", {"email": email, "password": pw, "displayName": name, "returnSecureToken": True})
        if "error" in r:
            q = req(f"https://identitytoolkit.googleapis.com/v1/projects/{a.project}/accounts:lookup", {"email": [email]}, a.token)
            uid = q["users"][0]["localId"]
        else:
            uid = r["localId"]
        req(f"https://identitytoolkit.googleapis.com/v1/projects/{a.project}/accounts:update",
            {"localId": uid, "emailVerified": True, "displayName": name, "password": pw}, a.token)
        doc = {"email": email, "full_name": name, "avatar_url": None, "phone": "+92 300 0000000", "date_of_birth": None,
               "marketing_opt_in": False, "unsubscribe_token": secrets.token_hex(12), "fcm_token": None, "is_active": True,
               "roles": roles, "created_at": now, "cart_coupon": None, "abandoned_reminder_sent": True, "is_demo": True}
        base = f"https://firestore.googleapis.com/v1/projects/{a.project}/databases/(default)/documents"
        req(f"{base}/users/{uid}", {"fields": {k: enc(v) for k, v in doc.items()}}, a.token, "PATCH")
        req(f"{base}/users/{uid}/points/welcome", {"fields": {k: enc(v) for k, v in {"points": 100, "reason": "Welcome bonus", "created_at": now}.items()}}, a.token, "PATCH")
        if roles == ["customer"]:
            req(f"{base}/users/{uid}/addresses/home", {"fields": {k: enc(v) for k, v in {"label": "Home", "recipient": name, "phone": "+92 300 0000000",
                "line1": "House 12, Street 4, Block B", "line2": None, "city": "Karachi", "province": "Sindh", "postal_code": "75500", "is_default": True, "created_at": now}.items()}}, a.token, "PATCH")
        print(email, uid, roles)

if __name__ == "__main__": main()
