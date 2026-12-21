"""Pipeline tests: each pipeline must fit, save, reload and predict. Run: python -m pytest ml/tests -q"""
import json, pathlib, subprocess, sys
ML = pathlib.Path(__file__).resolve().parents[1]

def run(*args):
    subprocess.run([sys.executable, *args], check=True, cwd=ML, capture_output=True)

def test_intent_pipeline(tmp_path):
    run("intent/train.py", "--data", "intent/data/seed.jsonl", "--out", str(tmp_path))
    art = json.loads((tmp_path / "intent_model.json").read_text(encoding="utf-8"))
    m = json.loads((tmp_path / "metrics.json").read_text(encoding="utf-8"))
    assert set(art["classes"]) >= {"stop", "search", "unknown"} and len(art["coef"]) == len(art["classes"])
    assert m["dataset"]["test"] > 0 and "macro_f1" in m["model"] and "baseline" in m
    # no paraphrase group may appear in both train and test (leakage check is structural: GroupShuffleSplit)

def test_intent_splits_have_no_group_leakage():
    sys.path.insert(0, str(ML / "intent"))
    import numpy as np
    from sklearn.model_selection import GroupShuffleSplit
    rows = [json.loads(l) for l in (ML / "intent/data/seed.jsonl").read_text(encoding="utf-8").splitlines()]
    g = np.array([r["group"] for r in rows])
    tr, te = next(GroupShuffleSplit(n_splits=1, test_size=0.3, random_state=13).split(rows, groups=g))
    assert not set(g[tr]) & set(g[te])

def test_recommender_pipeline(tmp_path):
    run("recommender/train.py", "--synthetic", "--out", str(tmp_path))
    m = json.loads((tmp_path / "metrics.json").read_text())
    for k in ("returning_users_time_split", "new_users"):
        for who in ("baseline", "model"):
            assert 0 <= m["results"][k][who]["ndcg@3"] <= 1
    assert "SYNTHETIC" in m["data"]

def test_seed_rows_are_valid_and_unique():
    rows = [json.loads(l) for l in (ML / "intent/data/seed.jsonl").read_text(encoding="utf-8").splitlines()]
    assert all(r["text"].strip() and r["intent"] and r["group"] and r["source"] == "seed-authored" for r in rows)
    assert len({r["text"].lower() for r in rows}) == len(rows)
