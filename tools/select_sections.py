#!/usr/bin/env python3
"""Builds the 50-books-per-section BookVerse catalogue plan (catalog_plan.json).
Gutenberg selection uses the official catalogue CSV; ranking favours famous titles
(current top downloads, 'Classics of Literature', 'Best Books Ever', Harvard Classics)."""
import csv, json, re, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from real_catalog import BOOKS as PDF_BOOKS, GK, GK_LIC, gk, os_, kup

W = sys.argv[1]
N = 50
SECTIONS = [
 # slug, name, kind, icon, color
 ("programming", "Programming", "field", "code", "#4F46E5"),
 ("electrical-engineering", "Electrical Engineering", "field", "bolt", "#F59E0B"),
 ("mathematics", "Mathematics", "field", "functions", "#9333EA"),
 ("science", "Science", "field", "science", "#059669"),
 ("business-economics", "Business & Economics", "field", "business_center", "#0F766E"),
 ("philosophy-psychology", "Philosophy & Psychology", "field", "psychology", "#DB2777"),
 ("history", "History", "field", "account_balance", "#B45309"),
 ("horror", "Horror", "genre", "nights_stay", "#7F1D1D"),
 ("mystery-suspense", "Mystery & Suspense", "genre", "search", "#334155"),
 ("adventure", "Adventure", "genre", "explore", "#0369A1"),
 ("romance", "Romance", "genre", "favorite", "#BE185D"),
 ("science-fiction-fantasy", "Science Fiction & Fantasy", "genre", "rocket_launch", "#4338CA"),
 ("classic-novels", "Classic Novels", "genre", "auto_stories", "#7C2D12"),
 ("short-stories", "Short Stories", "genre", "menu_book", "#0E7490"),
 ("childrens-books", "Children's Books", "genre", "child_care", "#F97316"),
 ("poetry", "Poetry", "genre", "history_edu", "#6D28D9"),
 ("drama-plays", "Drama & Plays", "genre", "theater_comedy", "#9F1239"),
 ("william-shakespeare", "William Shakespeare", "author", "person", "#1E3A8A"),
 ("christopher-marlowe", "Christopher Marlowe", "author", "person", "#3F3F46"),
 ("charles-dickens", "Charles Dickens", "author", "person", "#065F46"),
 ("arthur-conan-doyle", "Arthur Conan Doyle", "author", "person", "#1F2937"),
 ("edgar-allan-poe", "Edgar Allan Poe", "author", "person", "#111827"),
 ("h-g-wells", "H. G. Wells", "author", "person", "#155E75"),
 ("mark-twain", "Mark Twain", "author", "person", "#92400E"),
 ("rudyard-kipling", "Rudyard Kipling", "author", "person", "#365314"),
]
AUTHORS = {"william-shakespeare": "Shakespeare, William", "christopher-marlowe": "Marlowe, Christopher", "charles-dickens": "Dickens, Charles",
           "arthur-conan-doyle": "Doyle, Arthur Conan", "edgar-allan-poe": "Poe, Edgar Allan", "h-g-wells": "Wells, H. G.",
           "mark-twain": "Twain, Mark", "rudyard-kipling": "Kipling, Rudyard"}

def shelf(*names): return lambda r: any(n in r["Bookshelves"] for n in names)
def subj(*names): return lambda r: any(n.lower() in r["Subjects"].lower() for n in names)
def locc(*pre): return lambda r: any(c.strip().startswith(pre) for c in r["LoCC"].split(";") if c.strip())
def anyof(*fs): return lambda r: any(f(r) for f in fs)
GUT_RULES = {
 "mathematics": lambda r: (locc("QA")(r) and not locc("QA76")(r)) or subj("Geometry", "Algebra", "Calculus", "Arithmetic", "Trigonometry")(r),
 "science": anyof(locc("QB", "QC", "QD", "QE", "QH", "QK", "QL", "QM", "QR"), shelf("Science - Physics", "Science - Chemistry", "Science - Biology")),
 "business-economics": anyof(locc("HB", "HC", "HD", "HF", "HG", "HJ"), shelf("Economics", "Business/Management")),
 "philosophy-psychology": anyof(locc("B", "BC", "BD", "BF", "BH", "BJ"), shelf("Philosophy & Ethics", "Psychiatry/Psychology")),
 "history": shelf("Category: History - "),
 "horror": anyof(subj("Horror tales", "Ghost stories", "Vampires", "Gothic"), shelf("Horror", "Gothic Fiction")),
 "mystery-suspense": anyof(shelf("Crime, Thrillers and Mystery", "Detective Fiction", "Mystery Fiction"), subj("Detective and mystery", "Mystery fiction")),
 "adventure": shelf("Category: Adventure"),
 "romance": shelf("Category: Romance"),
 "science-fiction-fantasy": shelf("Science-Fiction & Fantasy", "Science Fiction", "Fantasy"),
 "classic-novels": lambda r: "Classics of Literature" in r["Bookshelves"] and "Novels" in r["Bookshelves"],
 "short-stories": shelf("Category: Short Stories"),
 "childrens-books": shelf("Children & Young Adult Reading", "Children's Fiction", "Children's Literature", "Children's Picture Books"),
 "poetry": shelf("Category: Poetry"),
 "drama-plays": shelf("Category: Plays/Films/Dramas"),
}
JUNK = re.compile(r"constant|places|prime|digits|sqrt|fakebook|hacker|cyberpunk|\bto \d|square root|\bpi\b|\be\b\"|number series|factorial|golden mean|computer|internet|unix|linux|zen and the art|the first \d|photos|monthly|annual|bible|free as in freedom|syntheses|field manual|roll call|preliminary revision|project trinity|trinity site", re.I)
BAD = re.compile(r"\b(vol\.?|volume|index of|complete works|works of|collected works|magazine|journal|periodical|number \d|no\. \d|part \d|punch|notes and queries|dictionary|encyclopaedia|catalogue|letters? of|bulletin|report|proceedings|\d{4}\))\b", re.I)

rows = [r for r in csv.DictReader(open(f"{W}/pg_catalog.csv", encoding="utf-8")) if r["Type"] == "Text" and r["Language"] == "en"]
top = set(int(x) for x in re.findall(r"/ebooks/(\d+)", open(f"{W}/top.html", encoding="utf-8", errors="ignore").read()))
def score(r):
    n, s = int(r["Text#"]), 0
    if n in top: s += 6
    if "Classics of Literature" in r["Bookshelves"] or "Best Books Ever" in r["Bookshelves"]: s += 3
    if "Harvard Classics" in r["Bookshelves"] or "Bestsellers" in r["Bookshelves"]: s += 1
    s += 2 if n < 2000 else 1 if n < 12000 else 0
    return (-s, n)
rows.sort(key=score)
def key(t): return re.sub(r"[^a-z0-9]", "", re.sub(r"^(the|a|an) ", "", t.lower().split("\n")[0].split(":")[0].split(";")[0]))[:28]
def clean_title(t): return re.sub(r"\s+", " ", t.replace("\n", " ")).strip()
def clean_authors(a):
    out = []
    for x in a.split(";"):
        x = re.sub(r",\s*\d{3,4}\??-\d{0,4}\??.*$|,\s*-?\d.*$|\[.*?\]|\(.*?\)", "", x).strip().strip(",")
        if not x: continue
        if "," in x: last, first = x.split(",", 1); x = f"{first.strip()} {last.strip()}"
        out.append(x)
    return out[:3] or ["Anonymous"]

pick = {s[0]: [] for s in SECTIONS}
books = {}   # gid -> record
used_keys = {s[0]: set() for s in SECTIONS}
def add(slug, r):
    k = key(r["Title"])
    if not k or BAD.search(r["Title"]) or len(r["Title"]) > 160: return False
    if slug in ("mathematics", "science", "history", "business-economics", "philosophy-psychology") and (JUNK.search(r["Title"]) or "Plays/Films" in r["Bookshelves"] or "Fiction" in r["Subjects"]): return False
    if any(k == x or (min(len(k), len(x)) >= 10 and (k.startswith(x) or x.startswith(k))) for x in used_keys[slug]): return False
    used_keys[slug].add(k)
    gid = int(r["Text#"])
    b = books.setdefault(gid, dict(src="gutenberg", gid=gid, url=f"https://www.gutenberg.org/cache/epub/{gid}/pg{gid}.txt",
        title=clean_title(r["Title"]), authors=clean_authors(r["Authors"]), year=None, license="Public domain",
        credit="Project Gutenberg", publisher="Project Gutenberg", sections=[]))
    b["sections"].append(slug); pick[slug].append(("g", gid)); b.setdefault("rank", {})[slug] = len(pick[slug]); return True

# 1. authors first (complete as possible)
for slug, a in AUTHORS.items():
    for r in rows:
        if len(pick[slug]) >= N: break
        if r["Authors"].startswith(a) or f"; {a}" in r["Authors"]:
            add(slug, r)
# 2. genres / fields from Gutenberg, reusing already chosen books first
pdf_counts = {"mathematics": 0, "science": 0, "business-economics": 0, "philosophy-psychology": 0}
pdfs = []
def P(slug, b): b = dict(b); b["sections"] = [slug]; pdfs.append(b); pick[slug].append(("p", b["title"])); b["rank"] = {slug: len(pick[slug])}
for b in PDF_BOOKS:
    s = b["section"]
    if b["src"] != "pdf": continue
    target = {"web-development": "programming", "databases": "programming", "mobile-development": "programming", "computer-science": "programming",
              "physics-science": "science", "business-finance": "business-economics", "psychology-philosophy": "philosophy-psychology"}.get(s, s)
    P(target, b)
# all remaining GoalKicker books -> programming
have = {b["title"] for b in pdfs}
for n, t in [("Haskell", "Haskell"), ("Perl", "Perl"), ("ObjectiveC", "Objective-C"), ("DotNETFramework", ".NET Framework"), ("EntityFramework", "Entity Framework"),
             ("Hibernate", "Hibernate"), ("PowerShell", "PowerShell"), ("RubyOnRails", "Ruby on Rails"), ("AngularJS", "AngularJS"), ("VBA", "VBA"),
             ("ExcelVBA", "Excel VBA"), ("LaTeX", "LaTeX"), ("HTML5Canvas", "HTML5 Canvas")]:
    t = f"{t} Notes for Professionals"
    if t not in have: P("programming", gk(n, t, "programming"))
P("programming", dict(src="pdf", url="https://www.ibiblio.org/kuphaldt/socratic/model/mod_c.pdf", title="Introduction to C Language Programming", authors=["Tony R. Kuphaldt"], section="programming", year=2023, license="CC BY 4.0", credit="Modular Electronics Learning project – Tony R. Kuphaldt", publisher="Modular Electronics Learning"))
# electrical modules
kh = open(f"{W}/kmodel.html", encoding="latin-1").read()
seen = set()
for m in re.finditer(r'<a href="(mod_[^"]+\.pdf)">([^<]+)</a>', kh):
    f, t = m.group(1), re.sub(r"\s+", " ", m.group(2)).strip()
    if f in seen or f in ("mod_intro.pdf", "mod_c.pdf"): continue
    seen.add(f)
    sec = "mathematics" if f in ("mod_trademath.pdf", "mod_algebra.pdf", "mod_trig.pdf", "mod_phasor.pdf") else "electrical-engineering"
    if len(pick[sec]) >= N: continue
    P(sec, dict(src="pdf", url=f"https://www.ibiblio.org/kuphaldt/socratic/model/{f}", title=t, authors=["Tony R. Kuphaldt"], section=sec, year=2023, license="CC BY 4.0", credit="Modular Electronics Learning project – Tony R. Kuphaldt", publisher="Modular Electronics Learning"))
for slug, rule in GUT_RULES.items():
    for r in rows:
        if len(pick[slug]) >= N: break
        if rule(r): add(slug, r)
# append author/genre slugs to any book that also qualifies (so a Poe tale shows in Horror if picked there)
plan = dict(sections=[dict(slug=s[0], name=s[1], kind=s[2], icon=s[3], color=s[4], count=len(pick[s[0]])) for s in SECTIONS],
            gutenberg=list(books.values()), pdfs=pdfs)
json.dump(plan, open(f"{W}/catalog_plan.json", "w"), indent=1)
for s in plan["sections"]: print(f'{s["count"]:3d}  {s["name"]}')
print("gutenberg books:", len(books), " pdf books:", len(pdfs))
