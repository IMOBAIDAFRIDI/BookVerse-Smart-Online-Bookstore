# BookVerse ML – training pipelines

Isolated environment (never shipped with the app):

```
python3 -m venv .venv && .venv/bin/pip install -r ml/requirements.lock
.venv/bin/python ml/intent/data/make_seed.py
.venv/bin/python ml/intent/train.py --data ml/intent/data/seed.jsonl --out ml/intent/artifacts
.venv/bin/python ml/recommender/train.py --synthetic --out ml/recommender/artifacts
.venv/bin/python -m pytest ml/tests -q
flutter test test/unit/intent_model_test.dart      # Dart port reproduces the Python probabilities
```

## Per-model status (2026-12-21)
| Model | Pipeline tested | Trained | Validated (beats baseline) | Integrated | Released | Blocker |
|---|---|---|---|---|---|---|
| 1. Multilingual intent | yes (pytest) | yes, on 107 **seed** examples | **no** – macro-F1 0.12 vs keyword baseline 0.52 on held-out paraphrase groups | Dart inference + parity test ready; app keeps keyword rules | no | needs a reviewed dataset (thousands of real-style commands per language, independent labels) |
| 2. Environment recommender | yes (pytest) | yes, on a **synthetic** fixture | **no** – NDCG@3 0.749 vs baseline 0.756 (synthetic) | app uses the baseline (reader's own recent choices; explicit request wins) | no | needs opt-in picker logs under separate training consent |
| 3. On-device facial cue classifier | no | no | no | camera inference disabled | no | **no licensed, consented landmark/expression dataset with deployment rights is available**; TensorFlow Lite export and MediaPipe web runtime not verified on target devices |

Nothing here claims production accuracy. Promotion rule (set before testing): a model must beat its
baseline on the agreed metric and keep the false-action rate ≤ 10 %; rollback = keep the previous
artifact / the rule-based fallback, which is always present in the app.

## Model cards
* **intent-0.1.0** – char 2–4-gram TF-IDF + logistic regression; classes: search, recommend, go_section, pick_up, sit, read, resume, narrate, explain, switch_scene, stop, purchase, unknown. Data: developer-authored seed (`intent/data/seed.jsonl`, provenance in `make_seed.py`). Limitations: tiny, unreviewed, no speaker variety; fails to generalise to unseen paraphrase groups. "Stop" is never left to the model.
* **rec-0.1.0-pipeline** – logistic scoring over 5 features; trained on synthetic users only. "Shown but not chosen" is not treated as dislike; explicit rejections are.
* **facial cues** – not built. Privacy design for when it is: frames processed only on the device, nothing (frames, landmarks, labels) stored or sent; per-session consent with timer and Stop; no emotion claims.
