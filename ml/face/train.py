"""Train the BookVerse reading-mood model from MediaPipe blendshapes.

Input : data/features.npz from prepare.py (52 blendshape scores per synthetic face + mood label).
Models: (a) hand-written blendshape rules (baseline), (b) multinomial logistic regression,
        (c) small MLP (52 -> 32 -> 6). The best model that beats the baseline is exported.
Split : stratified 70 / 15 / 15 (train / validation / test), fixed seed. Validation picks the
        model and the "unsure" confidence threshold; the test split is used once for the report.
Output: artifacts/face_mood_model.json  (weights for Dart + JS inference, no images)
        artifacts/metrics.json, artifacts/parity.json (inputs + expected outputs for the Dart test)
Gate  : test macro-F1 >= 0.40 AND >= baseline + 0.05, else the model is NOT accepted.
"""
import json, os, sys
import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix, f1_score
from sklearn.model_selection import train_test_split
from sklearn.neural_network import MLPClassifier
from sklearn.preprocessing import StandardScaler

SEED = 7
HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, "artifacts")


def baseline(X, names):
    """Simple, explainable rules on blendshapes – what you'd write without training."""
    i = {n: k for k, n in enumerate(names)}
    g = lambda r, *ks: np.mean([r[i[k]] for k in ks])
    out = []
    for r in X:
        smile, jaw, brow_up = g(r, "mouthSmileLeft", "mouthSmileRight"), r[i["jawOpen"]], r[i["browInnerUp"]]
        blink, frown, brow_down = g(r, "eyeBlinkLeft", "eyeBlinkRight"), g(r, "mouthFrownLeft", "mouthFrownRight"), g(r, "browDownLeft", "browDownRight")
        if smile > 0.4: out.append(0)                       # happy
        elif jaw > 0.35 and brow_up > 0.3: out.append(4)    # surprised
        elif blink > 0.5: out.append(3)                     # tired
        elif brow_down > 0.35: out.append(5)                # tense
        elif frown > 0.2 or brow_up > 0.4: out.append(2)    # sad
        else: out.append(1)                                 # focused
    return np.array(out)


def softmax(z):
    z = z - z.max(axis=1, keepdims=True)
    e = np.exp(z)
    return e / e.sum(axis=1, keepdims=True)


def main():
    d = np.load(os.path.join(HERE, "data/features.npz"))
    X, y, names, moods, group = d["X"].astype(np.float64), d["y"].astype(int), list(d["names"]), list(d["moods"]), d["group"]
    idx = np.arange(len(y))
    tr, rest = train_test_split(idx, test_size=0.30, stratify=y, random_state=SEED)
    va, te = train_test_split(rest, test_size=0.50, stratify=y[rest], random_state=SEED)
    sc = StandardScaler().fit(X[tr])
    Z = sc.transform(X)

    # class weights so rare moods (tired) are not ignored
    cw = {c: len(tr) / (len(moods) * max(1, (y[tr] == c).sum())) for c in range(len(moods))}
    cands = {
        "logreg": LogisticRegression(C=1.0, max_iter=3000, class_weight=cw),
        "mlp": MLPClassifier(hidden_layer_sizes=(32,), alpha=1e-3, max_iter=600, early_stopping=True, random_state=SEED),
    }
    val = {}
    for k, m in cands.items():
        if k == "mlp":  # MLP has no class_weight: oversample the train split instead
            rng = np.random.default_rng(SEED)
            top = max((y[tr] == c).sum() for c in range(len(moods)))
            bal = np.concatenate([rng.choice(tr[y[tr] == c], top, replace=True) for c in range(len(moods))])
            m.fit(Z[bal], y[bal])
        else:
            m.fit(Z[tr], y[tr])
        val[k] = f1_score(y[va], m.predict(Z[va]), average="macro")
    base_val = f1_score(y[va], baseline(X[va], names), average="macro")
    best = max(val, key=val.get)
    model = cands[best]

    # "unsure" threshold: lowest max-probability at which validation precision of kept answers >= 0.6
    pv = model.predict_proba(Z[va])
    thr = 0.0
    for t in np.arange(0.2, 0.9, 0.02):
        keep = pv.max(1) >= t
        if keep.mean() < 0.3: break
        if (pv.argmax(1)[keep] == y[va][keep]).mean() >= 0.6: thr = float(round(t, 2)); break

    # ---- test (used once) ----
    pt = model.predict_proba(Z[te]); yp = pt.argmax(1)
    yb = baseline(X[te], names)
    f1m, f1b = f1_score(y[te], yp, average="macro"), f1_score(y[te], yb, average="macro")
    keep = pt.max(1) >= thr
    groups = {}
    for g in sorted(set(group[te])):
        s = group[te] == g
        if s.sum() >= 30: groups[g] = {"n": int(s.sum()), "accuracy": round(float(accuracy_score(y[te][s], yp[s])), 3)}
    acc = accuracy_score(y[te], yp)
    worst = min(groups.values(), key=lambda v: v["accuracy"]) if groups else None
    accepted = bool(f1m >= 0.40 and f1m >= f1b + 0.05)
    metrics = {
        "dataset": "laion/emonet-face-binary (CC BY 4.0, synthetic faces, expert majority labels)",
        "features": "MediaPipe Face Landmarker blendshapes (52)", "moods": moods,
        "sizes": {"train": len(tr), "validation": len(va), "test": len(te)},
        "class_counts": {m: int((y == k).sum()) for k, m in enumerate(moods)},
        "validation_macro_f1": {**{k: round(v, 3) for k, v in val.items()}, "baseline": round(base_val, 3)},
        "chosen": best, "unsure_threshold": thr,
        "test": {"accuracy": round(float(acc), 3), "macro_f1": round(float(f1m), 3), "baseline_macro_f1": round(float(f1b), 3),
                 "baseline_accuracy": round(float(accuracy_score(y[te], yb)), 3),
                 "answered_share_at_threshold": round(float(keep.mean()), 3),
                 "accuracy_when_answered": round(float((yp[keep] == y[te][keep]).mean()), 3) if keep.any() else None,
                 "per_class": classification_report(y[te], yp, target_names=moods, output_dict=True, zero_division=0),
                 "confusion": confusion_matrix(y[te], yp).tolist()},
        "fairness_by_group_test": groups,
        "fairness_gap": round(float(acc - worst["accuracy"]), 3) if worst else None,
        "gate": "test macro-F1 >= 0.40 and >= baseline + 0.05", "accepted": accepted,
        "caveat": "Trained and tested on synthetic faces only. Real-webcam accuracy is unknown until measured with consenting testers.",
    }
    os.makedirs(ART, exist_ok=True)
    json.dump(metrics, open(os.path.join(ART, "metrics.json"), "w"), indent=2)

    # ---- export: standardisation + dense layers (logreg = one layer, mlp = relu hidden + softmax) ----
    if best == "logreg":
        layers = [{"w": model.coef_.T.tolist(), "b": model.intercept_.tolist(), "act": "softmax"}]
    else:
        layers = [{"w": model.coefs_[0].tolist(), "b": model.intercepts_[0].tolist(), "act": "relu"},
                  {"w": model.coefs_[1].tolist(), "b": model.intercepts_[1].tolist(), "act": "softmax"}]
    export = {"version": 1, "feature_names": names, "mean": sc.mean_.tolist(), "scale": sc.scale_.tolist(),
              "layers": layers, "labels": moods, "unsure_threshold": thr, "accepted": accepted,
              "test_macro_f1": round(float(f1m), 3), "dataset": "laion/emonet-face-binary CC BY 4.0"}
    json.dump(export, open(os.path.join(ART, "face_mood_model.json"), "w"))

    # parity vectors: numpy forward pass on 5 test rows (the Dart test must match)
    def fwd(x):
        h = (np.array(x) - sc.mean_) / sc.scale_
        for L in layers:
            h = h @ np.array(L["w"]) + np.array(L["b"])
            h = np.maximum(h, 0) if L["act"] == "relu" else softmax(h[None])[0]
        return h
    rows = te[:5]
    json.dump([{"x": X[r].tolist(), "p": fwd(X[r]).tolist()} for r in rows], open(os.path.join(ART, "parity.json"), "w"))
    assert np.allclose([fwd(X[r]) for r in rows], model.predict_proba(Z[rows]), atol=1e-6)
    print(json.dumps({k: metrics[k] for k in ["chosen", "validation_macro_f1", "unsure_threshold", "accepted", "fairness_gap"]}, indent=1))
    print(json.dumps({k: v for k, v in metrics["test"].items() if k not in ("per_class", "confusion")}, indent=1))
    return 0 if accepted else 2


if __name__ == "__main__":
    sys.exit(main())
