"""Trains, evaluates and exports the multilingual (English / Urdu / Roman Urdu) command intent model.

    python intent/train.py --data intent/data/seed.jsonl --out intent/artifacts

Features: character 2–4-grams of the normalised text (works for Urdu script, Roman Urdu spelling
variants and English), TF-IDF, multinomial logistic regression. The model is exported as plain JSON
(vocabulary, idf, weights) so the Flutter app can run it on-device in pure Dart – no runtime added.
Splits keep whole paraphrase groups together (GroupShuffleSplit, fixed seed) to prevent leakage.
"""
import argparse, json, pathlib, re, unicodedata
import numpy as np
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import classification_report, confusion_matrix, f1_score
from sklearn.model_selection import GroupShuffleSplit

SEED = 13
# agreed BEFORE looking at test results
ACCEPT = {"macro_f1_over_baseline": 0.05, "max_false_action_rate": 0.10}

def norm(t: str) -> str:
    t = unicodedata.normalize("NFKC", t).lower()
    t = re.sub(r"[^\w\s]", " ", t)
    return " " + re.sub(r"\s+", " ", t).strip() + " "

# simple keyword baseline (what the app did before the model)
RULES = [("stop", r"\b(stop|ruk|cancel|never mind)\b|رکو|بند"), ("search", r"search|dhund|dhoond|find|look for|تلاش|سرچ"),
         ("recommend", r"recommend|suggest|batao|seekh|learn|تجویز|سیکھ"), ("go_section", r"section|سیکشن|go to"),
         ("purchase", r"buy|khareed|cart|خرید"), ("narrate", r"read .*to me|aloud|sunao|سناؤ"), ("explain", r"explain|samjhao|summar|khulasa|سمجھاؤ|خلاصہ"),
         ("switch_scene", r"cafe|garden|peaceful|environment|کیفے|باغ|پرسکون"), ("sit", r"sit|baith|seat|بیٹھ"), ("pick_up", r"pick|uthao|grab|shelf|اٹھاؤ"),
         ("resume", r"continue|resume|ruka|pichli|جاری|رکا"), ("read", r"open|kholo|read|parh|کھولو|پڑھ")]
def baseline(t):
    for intent, rx in RULES:
        if re.search(rx, t.lower()): return intent
    return "unknown"

def load(p):
    rows = [json.loads(l) for l in pathlib.Path(p).read_text(encoding="utf-8").splitlines() if l.strip()]
    seen, out = set(), []
    for r in rows:  # validation + de-duplication
        assert r["text"].strip() and r["intent"] and r["group"], r
        k = norm(r["text"])
        if k in seen: continue
        seen.add(k); out.append(r)
    return out

def predict_with_threshold(clf, X, thr, classes):
    P = clf.predict_proba(X)
    best = P.argmax(1)
    return [classes[i] if P[j, i] >= thr else "unknown" for j, i in enumerate(best)], P

def false_action_rate(y, yp):
    acted = [(a, b) for a, b in zip(y, yp) if b != "unknown"]
    return sum(a != b for a, b in acted) / max(1, len(acted))

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--data", required=True); ap.add_argument("--out", required=True)
    a = ap.parse_args(); out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    rows = load(a.data)
    X = [norm(r["text"]) for r in rows]; y = np.array([r["intent"] for r in rows]); g = np.array([r["group"] for r in rows])
    # every intent has ≥2 groups, so hold out whole groups: test = 1 group per intent (where possible)
    gss = GroupShuffleSplit(n_splits=1, test_size=0.3, random_state=SEED)
    tr, te = next(gss.split(X, y, g))
    gss2 = GroupShuffleSplit(n_splits=1, test_size=0.25, random_state=SEED + 1)
    tr2, va = next(gss2.split([X[i] for i in tr], y[tr], g[tr])); tr_i, va_i = tr[tr2], tr[va]
    vec = TfidfVectorizer(analyzer="char", ngram_range=(2, 4), sublinear_tf=True, min_df=1, max_features=4000)
    clf = LogisticRegression(C=8.0, max_iter=4000, random_state=SEED)
    Xtr = vec.fit_transform([X[i] for i in tr_i]); clf.fit(Xtr, y[tr_i])
    classes = list(clf.classes_)
    # tune the confidence threshold on validation only
    Xva = vec.transform([X[i] for i in va_i]); best = (0.0, -1)
    for thr in [0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.5]:
        yp, _ = predict_with_threshold(clf, Xva, thr, classes)
        f = f1_score(y[va_i], yp, average="macro", zero_division=0)
        if f > best[1]: best = (thr, f)
    thr = best[0]
    # final fit on train+val, single evaluation on the untouched test groups
    tv = np.concatenate([tr_i, va_i])
    vec.fit([X[i] for i in tv]); clf.fit(vec.transform([X[i] for i in tv]), y[tv])
    Xte = vec.transform([X[i] for i in te]); yp, _ = predict_with_threshold(clf, Xte, thr, list(clf.classes_))
    yb = [baseline(rows[i]["text"]) for i in te]
    labels = sorted(set(y))
    m = {"dataset": {"total": len(rows), "train": len(tr_i), "val": len(va_i), "test": len(te), "source": "seed-authored (unreviewed)"},
         "threshold": thr,
         "model": {"macro_f1": f1_score(y[te], yp, average="macro", zero_division=0), "false_action_rate": false_action_rate(y[te], yp),
                   "rejection_rate": sum(p == "unknown" for p in yp) / len(yp)},
         "baseline": {"macro_f1": f1_score(y[te], yb, average="macro", zero_division=0), "false_action_rate": false_action_rate(y[te], yb)},
         "per_class": classification_report(y[te], yp, labels=labels, output_dict=True, zero_division=0),
         "confusion": {"labels": labels, "matrix": confusion_matrix(y[te], yp, labels=labels).tolist()},
         "per_language": {}}
    for lg in ["en", "roman_ur", "ur"]:
        idx = [k for k, i in enumerate(te) if rows[i]["lang"] == lg]
        if idx: m["per_language"][lg] = f1_score([y[te][k] for k in idx], [yp[k] for k in idx], average="macro", zero_division=0)
    m["accepted"] = (m["model"]["macro_f1"] - m["baseline"]["macro_f1"] >= ACCEPT["macro_f1_over_baseline"]) and m["model"]["false_action_rate"] <= ACCEPT["max_false_action_rate"]
    m["acceptance_rule"] = ACCEPT
    m["status"] = "pipeline check – seed data is not independently reviewed; not a production accuracy claim"
    # export for on-device Dart inference
    vocab = {k: int(v) for k, v in vec.vocabulary_.items()}
    art = {"version": "intent-0.1.0", "classes": list(clf.classes_), "threshold": thr, "ngram": [2, 4],
           "vocab": vocab, "idf": vec.idf_.round(6).tolist(), "coef": clf.coef_.round(6).tolist(), "intercept": clf.intercept_.round(6).tolist()}
    (out / "intent_model.json").write_text(json.dumps(art, ensure_ascii=False), encoding="utf-8")
    # parity fixtures: the Dart port must reproduce these probabilities
    probe = ["take me to the horror section", "ruk jao", "یہ کتاب خریدنی ہے", "mujhe python seekhni hai", "what is the weather"]
    P = clf.predict_proba(vec.transform([norm(t) for t in probe]))
    (out / "parity.json").write_text(json.dumps([{"text": t, "probs": dict(zip(clf.classes_, p.round(6).tolist()))} for t, p in zip(probe, P)], ensure_ascii=False), encoding="utf-8")
    (out / "metrics.json").write_text(json.dumps(m, indent=1, ensure_ascii=False), encoding="utf-8")
    print(json.dumps({k: m[k] for k in ["dataset", "threshold", "model", "baseline", "per_language", "accepted"]}, indent=1))

if __name__ == "__main__":
    main()
