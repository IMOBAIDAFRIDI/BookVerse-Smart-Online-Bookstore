#!/usr/bin/env python3
"""
Seeds the BookVerse demo catalogue into Cloud Firestore (REST API).

  python tools/seed_firestore.py --project bookverse-1214-13658 --token "$(gcloud auth print-access-token)"

Book metadata (title, author, ISBN, cover, year, publisher) comes from the
Open Library public API (tools/catalog.json). ALL PRICES ARE CLEARLY LABELLED
DEMO DATA. PDF prices are derived exactly as the server does (50 %).
"""
import argparse, datetime as dt, hashlib, json, re, sys, urllib.request, uuid

NS = uuid.UUID("6f1c2b0e-4b1a-4c55-9a77-b00c5e7e5000")
CATS = [("Fiction","fiction","auto_stories","#7C3AED"),("Non-Fiction","non-fiction","lightbulb","#0EA5E9"),
 ("Mystery","mystery","search","#334155"),("Horror","horror","nights_stay","#991B1B"),("History","history","account_balance","#B45309"),
 ("Science","science","science","#059669"),("Technology","technology","memory","#2563EB"),("Programming","programming","code","#4F46E5"),
 ("Artificial Intelligence","artificial-intelligence","psychology","#9333EA"),("Business","business","business_center","#0F766E"),
 ("Finance","finance","savings","#15803D"),("Psychology","psychology","self_improvement","#DB2777"),("Self Development","self-development","trending_up","#EA580C"),
 ("Islamic Books","islamic-books","mosque","#047857"),("Educational Books","educational-books","school","#1D4ED8"),
 ("Children's Books","childrens-books","child_care","#F59E0B"),("Urdu Literature","urdu-literature","history_edu","#7C2D12"),
 ("English Literature","english-literature","menu_book","#6D28D9"),("Biography","biography","person","#475569"),("Philosophy","philosophy","balance","#0E7490")]
DISC = [0,10,15,20,25,25,30,35,40,50,60,80]

def uid(*k): return str(uuid.uuid5(NS, "|".join(k)))
def h(s): return int(hashlib.sha256(s.encode()).hexdigest(), 16)

def enc(v):
    if v is None: return {"nullValue": None}
    if isinstance(v, bool): return {"booleanValue": v}
    if isinstance(v, int): return {"integerValue": str(v)}
    if isinstance(v, float): return {"integerValue": str(int(v))} if v.is_integer() else {"doubleValue": v}
    if isinstance(v, str): return {"stringValue": v}
    if isinstance(v, list): return {"arrayValue": {"values": [enc(x) for x in v]}}
    if isinstance(v, dict): return {"mapValue": {"fields": {k: enc(x) for k, x in v.items()}}}
    raise TypeError(type(v))

def derive(orig, sell, status, pdf_ref=True):
    disc = 0 if not orig else round((orig - sell) / orig * 100, 2)
    return {"hard_selling_price": float(sell), "hard_original_price": float(orig) if orig else None,
            "pdf_selling_price": sell / 2, "pdf_original_price": orig / 2 if orig else None,
            "discount_percent": float(disc), "price_status": status, "pdf_reference_confirmed": pdf_ref and status != "unverified"}

def build():
    now = dt.datetime.now(dt.timezone.utc)
    docs = {}
    for i, (n, s, ic, c) in enumerate(CATS):
        docs[f"categories/{s}"] = {"name": n, "slug": s, "icon": ic, "color_hex": c, "sort_order": i, "is_active": True}
    cat = json.load(open(__file__.rsplit("/", 1)[0] + "/catalog.json"))
    seen = set()
    for b in cat:
        bid = uid("book", b["title"], b["authors"][0])
        hv = h(b["title"])
        special = b["title"] == "Clean Code"
        if special: orig, sell = 15000, 3000
        else:
            orig = 1200 + (hv % 60) * 100 + (3000 if b["category"] in ("Programming", "Artificial Intelligence", "Educational Books") else 0)
            sell = round(orig * (100 - DISC[hv % len(DISC)]) / 100 / 10) * 10
        status = "unverified" if (hv % 17 == 0 and not special) else "demo"
        isbn = b["isbn13"] if b["isbn13"] and b["isbn13"] not in seen else None
        if isbn: seen.add(isbn)
        yr = b["year"] if b["year"] and b["year"] <= 2026 else None
        subj = ", ".join(x.lower() for x in (b.get("subjects") or [])[:4])
        slug = [s for (n, s, _, _) in CATS if n == b["category"]][0]
        pd = bool(b.get("public_domain"))
        desc = (f"{b['title']} by {', '.join(b['authors'])} is part of our {b['category']} collection" + (f", first published in {yr}" if yr else "") + "."
                + (f" Readers come to it for its take on {subj}." if subj else "")
                + " Available as a printed hard copy delivered to your door, or as an instant PDF at exactly half the price."
                + " [Demo catalogue entry – description written by BookVerse for demonstration.]")
        stock = 0 if hv % 23 == 0 else (3 if hv % 11 == 0 else 10 + hv % 70)
        docs[f"books/{bid}"] = {
            "title": b["title"], "title_lower": b["title"].lower(), "subtitle": None, "description": desc, "isbn13": isbn,
            "authors": b["authors"], "publisher": (b.get("publisher") or None), "publication_year": yr, "pages": b.get("pages"),
            "language": b["language"], "cover_url": f"https://covers.openlibrary.org/b/id/{b['cover_id']}-L.jpg" if b["cover_id"] else None,
            "categories": [b["category"]], "category_slugs": [slug],
            **derive(orig if status != "unverified" else None, sell, status),
            "original_price_source": "DEMO DATA – illustrative price for the academic demonstration, not a verified retail price" if status == "demo" else None,
            "original_price_verified_at": now.isoformat() if status == "demo" else None,
            "hard_available": True, "pdf_available": True, "pdf_rights": "public_domain" if pd else "demo_placeholder",
            "stock": stock, "low_stock_threshold": 5, "is_featured": bool(hv % 9 == 0 or special), "ai_summary_allowed": True, "is_archived": False,
            "is_demo": True, "popularity": hv % 500, "rating": 0.0, "review_count": 0, "has_sample": False,
            "pdf_path": f"book-pdfs/{bid}.pdf", "sample_path": f"samples/{bid}.pdf",
            "metadata_source": "Open Library " + (b.get("ol_key") or ""), "slug": re.sub(r"[^a-z0-9]+", "-", b["title"].lower()).strip("-")[:60] + "-" + bid[:6],
            "created_at": (now - dt.timedelta(days=hv % 120)).isoformat(), "updated_at": now.isoformat(),
        }
    year = now + dt.timedelta(days=365)
    for code, d, t, v, mn, mx, ap, ends, lim, per in [
        ("WELCOME10", "10% off your first order (demo)", "percent", 10, 1000, 1000, "all", year, None, 1),
        ("READMORE", "Rs. 300 off orders above Rs. 3,000 (demo)", "fixed", 300, 3000, None, "all", year, None, 3),
        ("PDF20", "20% off PDF books (demo)", "percent", 20, 0, 2000, "pdf", now + dt.timedelta(days=180), 500, 2),
        ("EXPIRED5", "Expired test coupon", "percent", 5, 0, None, "all", now - dt.timedelta(days=1), None, 1)]:
        docs[f"coupons/{code}"] = {"code": code, "description": d, "discount_type": t, "value": v, "min_order": mn, "max_discount": mx, "applies_to": ap,
                                   "starts_at": (now - dt.timedelta(days=2)).isoformat(), "ends_at": ends.isoformat(), "usage_limit": lim, "per_user_limit": per, "times_used": 0, "is_active": True}
    for i, (t, s, cl, r, g) in enumerate([
        ("Winter Reading Festival", "Up to 80% off selected titles (demo pricing)", "Shop the sale", "/search?sort=discount", ["#7C3AED", "#101828"]),
        ("PDFs at half price – always", "Every digital edition costs exactly 50% of the hard copy", "Browse PDFs", "/search?pdf=1", ["#101828", "#4F46E5"]),
        ("Learn to code", "Programming & AI books for every level", "Explore", "/category/programming", ["#0F766E", "#101828"])]):
        docs[f"banners/banner{i+1}"] = {"title": t, "subtitle": s, "cta_label": cl, "cta_route": r, "gradient": g, "sort_order": i + 1, "is_active": True, "ends_at": None}
    top = sorted([(k, v) for k, v in docs.items() if k.startswith("books/") and v["price_status"] == "demo"], key=lambda kv: -kv[1]["discount_percent"])[:10]
    docs["flashSales/midnight"] = {"title": "Midnight Flash Sale", "starts_at": (now - dt.timedelta(hours=1)).isoformat(),
                                   "ends_at": (now + dt.timedelta(days=3)).isoformat(), "is_active": True, "book_ids": [k.split("/")[1] for k, _ in top]}
    docs["settings/app"] = {"delivery_fee": 250, "free_delivery_threshold": 5000, "loyalty_points_per_100": 1, "estimated_delivery_days": 4,
                            "payment_mode": "sandbox", "store_name": "BookVerse", "support_email": "support@bookverse.pk",
                            "ai_assistant": {"enabled": True, "model": "gemini-3.5-flash", "max_recommendations": 6}}
    docs["counters/orders"] = {"value": 1000}
    return docs

def commit(project, token, docs):
    url = f"https://firestore.googleapis.com/v1/projects/{project}/databases/(default)/documents:batchWrite"
    items = list(docs.items())
    for i in range(0, len(items), 400):
        writes = [{"update": {"name": f"projects/{project}/databases/(default)/documents/{k}", "fields": {f: enc(x) for f, x in v.items()}}} for k, v in items[i:i+400]]
        req = urllib.request.Request(url, data=json.dumps({"writes": writes}).encode(), headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
        r = json.load(urllib.request.urlopen(req))
        bad = [s for s in r.get("status", []) if s.get("code")]
        print(f"wrote {len(writes)} docs, errors: {len(bad)}", bad[:2])

if __name__ == "__main__":
    ap = argparse.ArgumentParser(); ap.add_argument("--project", required=True); ap.add_argument("--token", required=True)
    a = ap.parse_args(); d = build(); print(len(d), "documents"); commit(a.project, a.token, d)
