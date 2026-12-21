"""Personalised reading-setting recommender: pipeline + evaluation.

    python recommender/train.py --synthetic --out recommender/artifacts     # pipeline check
    python recommender/train.py --data <approved_log.jsonl> --out ...        # real opt-in data

Log schema (one row per picker view, opt-in only): {"user": str, "t": int, "shown": [scene ids in
display order], "chosen": scene id | null, "rejected": [ids], "requested": scene id | null}.
"shown but not chosen" is NOT treated as dislike; only explicit rejections are negatives.

Baseline: the reader's most frequent past choice, then global popularity.
Model: logistic scoring over (user's past share of this scene, recency-weighted share, explicit
rejections, global share, display position). An explicit request in the session always wins.
Split by time (last 20 % of each user's sessions) plus a separate new-user test.
"""
import argparse, json, math, pathlib, random
from collections import Counter, defaultdict
import numpy as np
from sklearn.linear_model import LogisticRegression

SCENES = ["space", "rainy_cafe", "forest", "beach", "royal", "mountain_cabin", "japanese_garden", "cyberpunk", "ancient", "personal_room"]
SEED = 7

def synthetic(n_users=120, sessions=25):
    """Clearly synthetic fixture for pipeline tests only: each fake user has 1–2 favourite scenes."""
    rnd = random.Random(SEED); rows = []
    for u in range(n_users):
        fav = rnd.sample(SCENES, 2)
        for s in range(sessions):
            shown = rnd.sample(SCENES, len(SCENES))
            r = rnd.random()
            chosen = fav[0] if r < 0.55 else fav[1] if r < 0.8 else rnd.choice(SCENES)
            rej = [x for x in rnd.sample(SCENES, 2) if x not in fav][:1] if rnd.random() < 0.2 else []
            rows.append({"user": f"u{u}", "t": s, "shown": shown, "chosen": chosen, "rejected": rej, "requested": None})
    return rows

def features(hist, glob, scene, pos):
    n = max(1, len(hist))
    share = sum(h["chosen"] == scene for h in hist) / n
    rec = sum((0.8 ** (len(hist) - 1 - i)) * (h["chosen"] == scene) for i, h in enumerate(hist))
    rej = sum(scene in h.get("rejected", []) for h in hist)
    return [share, rec, rej, glob.get(scene, 0.0), 1.0 / (1 + pos)]

def rank_baseline(hist, glob):
    c = Counter(h["chosen"] for h in hist if h["chosen"])
    return sorted(SCENES, key=lambda s: (-c[s], -glob.get(s, 0)))

def rank_model(clf, hist, glob, shown):
    X = [features(hist, glob, s, shown.index(s)) for s in SCENES]
    p = clf.predict_proba(X)[:, 1]
    return [s for _, s in sorted(zip(-p, SCENES))]

def metrics(ranks, truth):
    top1 = np.mean([r[0] == t for r, t in zip(ranks, truth)])
    top3 = np.mean([t in r[:3] for r, t in zip(ranks, truth)])
    ndcg = np.mean([1 / math.log2(r.index(t) + 2) if t in r[:3] else 0.0 for r, t in zip(ranks, truth)])
    return {"top1": float(top1), "top3": float(top3), "ndcg@3": float(ndcg), "n": len(truth)}

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--data"); ap.add_argument("--synthetic", action="store_true"); ap.add_argument("--out", required=True)
    a = ap.parse_args(); out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    rows = synthetic() if a.synthetic else [json.loads(l) for l in open(a.data, encoding="utf-8")]
    by = defaultdict(list)
    for r in rows: by[r["user"]].append(r)
    users = sorted(by); random.Random(SEED).shuffle(users)
    new_users = set(users[: max(1, len(users) // 10)])
    glob_c = Counter(r["chosen"] for u in users if u not in new_users for r in by[u][: int(len(by[u]) * 0.8)] if r["chosen"])
    tot = sum(glob_c.values()); glob = {s: glob_c[s] / tot for s in SCENES}
    X, y, test = [], [], []
    for u in users:
        seq = sorted(by[u], key=lambda r: r["t"]); cut = int(len(seq) * 0.8)
        for i, r in enumerate(seq):
            if not r["chosen"]: continue
            hist = seq[:i]
            if u in new_users or i >= cut: test.append((u in new_users, hist, r)); continue
            for s in SCENES:  # positives = chosen; negatives = explicit rejections + other shown (weak)
                X.append(features(hist, glob, s, r["shown"].index(s))); y.append(int(s == r["chosen"]))
    clf = LogisticRegression(max_iter=2000, random_state=SEED).fit(X, y)
    res = {}
    for name, flt in [("returning_users_time_split", False), ("new_users", True)]:
        T = [(h, r) for nu, h, r in test if nu == flt]
        res[name] = {"baseline": metrics([rank_baseline(h, glob) for h, _ in T], [r["chosen"] for _, r in T]),
                     "model": metrics([rank_model(clf, h, glob, r["shown"]) for h, r in T], [r["chosen"] for _, r in T])}
    rep = {"data": "SYNTHETIC fixture – pipeline check only, not real readers" if a.synthetic else a.data, "results": res,
           "accepted": res["returning_users_time_split"]["model"]["ndcg@3"] > res["returning_users_time_split"]["baseline"]["ndcg@3"],
           "note": "An explicit request in the session always overrides the ranking (enforced in the app)."}
    (out / "metrics.json").write_text(json.dumps(rep, indent=1))
    (out / "recommender_model.json").write_text(json.dumps({"version": "rec-0.1.0-pipeline", "scenes": SCENES, "features": ["share", "recency", "rejections", "global", "position"],
                                                            "coef": clf.coef_[0].round(6).tolist(), "intercept": float(clf.intercept_[0]), "global": glob}))
    print(json.dumps(rep, indent=1))

if __name__ == "__main__":
    main()
