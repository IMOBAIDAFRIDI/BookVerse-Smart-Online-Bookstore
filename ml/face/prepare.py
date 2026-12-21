"""Prepare the facial-expression training set for BookVerse.

Dataset: LAION EmoNet-Face Binary (https://huggingface.co/datasets/laion/emonet-face-binary)
  * License: CC BY 4.0 (commercial use allowed with attribution) – checked 2026-12-21.
  * All faces are AI-generated (no real people); labels are expert votes (present / absent).
  * The dataset card forbids use in high-stakes settings (workplace/school emotion monitoring,
    surveillance, law enforcement, hiring, credit, insurance). BookVerse only uses the output to
    suggest a reading scene, on the reader's own device, after they switch the camera on.

Feature extractor: MediaPipe Face Landmarker (Apache 2.0) – 52 blendshape scores per face.
Only these 52 numbers + the label are written to disk; images are streamed and discarded.

Usage: python prepare.py --out data/features.npz [--limit N]
"""
import argparse, ast, io, json, os, sys, urllib.request
import numpy as np, pyarrow.parquet as pq
from PIL import Image
import mediapipe as mp
from mediapipe.tasks import python as mpp
from mediapipe.tasks.python import vision

BASE = "https://huggingface.co/datasets/laion/emonet-face-binary/resolve/main/data/"
SHARDS = [f"train-0000{i}-of-00005.parquet" for i in range(5)]
MODEL_URL = "https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task"

# 40 EmoNet emotions -> 6 reading moods used by BookVerse (None = not used).
MOODS = ["happy", "focused", "sad", "tired", "surprised", "tense"]
MAP = {
    **dict.fromkeys(["Amusement", "Elation", "Contentment", "Pleasure/Ecstasy", "Relief", "Pride", "Triumph",
                     "Thankfulness/Gratitude", "Affection", "Hope/Enthusiasm/Optimism", "Teasing"], "happy"),
    **dict.fromkeys(["Concentration", "Contemplation", "Interest", "Doubt", "Confusion"], "focused"),
    **dict.fromkeys(["Sadness", "Disappointment", "Hopelessness", "Distress", "Longing", "Pain", "Shame", "Embarrassment"], "sad"),
    **dict.fromkeys(["Fatigue/Exhaustion", "Emotional Numbness"], "tired"),
    **dict.fromkeys(["Astonishment/Surprise", "Awe", "Fear"], "surprised"),
    **dict.fromkeys(["Anger", "Impatience and Irritability", "Bitterness", "Contempt", "Disgust", "Sourness",
                     "Malevolence/Malice", "Jealousy & Envy"], "tense"),
}

def majority_present(label_raw, emotion):
    """True if most experts said the target emotion is present."""
    votes = [v[emotion] for d in ast.literal_eval(label_raw) for v in d.values() if emotion in v]
    return len(votes) > 0 and sum(votes) * 2 > len(votes)

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--out", default="data/features.npz"); ap.add_argument("--cache", default="/home/claude/ml_data/emonet"); ap.add_argument("--limit", type=int, default=0)
    a = ap.parse_args(); os.makedirs(a.cache, exist_ok=True); os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
    model = os.path.join(a.cache, "face_landmarker.task")
    if not os.path.exists(model): urllib.request.urlretrieve(MODEL_URL, model)
    lm = vision.FaceLandmarker.create_from_options(vision.FaceLandmarkerOptions(
        base_options=mpp.BaseOptions(model_asset_path=model), output_face_blendshapes=True, num_faces=1))
    X, y, emo, groups, names, skipped = [], [], [], [], None, {"unmapped": 0, "not_majority": 0, "no_face": 0}
    n = 0
    for sh in SHARDS:
        path = os.path.join(a.cache, sh)
        if not os.path.exists(path):
            print("downloading", sh, flush=True); urllib.request.urlretrieve(BASE + sh, path + ".part"); os.rename(path + ".part", path)
        pf = pq.ParquetFile(path)
        feats = json.loads(pf.schema_arrow.metadata[b"huggingface"])["info"]["features"]
        EMO, ETH, GEN = feats["emotion"]["names"], feats["ethnicity"]["names"], feats["gender"]["names"]
        for rg in range(pf.num_row_groups):
          for r in pf.read_row_group(rg, columns=["path", "emotion", "label", "ethnicity", "gender"]).to_pylist():
            em = EMO[r["emotion"]]
            mood = MAP.get(em)
            if mood is None: skipped["unmapped"] += 1; continue
            if not majority_present(r["label"], em): skipped["not_majority"] += 1; continue
            img = Image.open(io.BytesIO(r["path"]["bytes"])).convert("RGB")
            res = lm.detect(mp.Image(image_format=mp.ImageFormat.SRGB, data=np.asarray(img)))
            if not res.face_blendshapes: skipped["no_face"] += 1; continue
            bs = res.face_blendshapes[0]
            names = names or [c.category_name for c in bs]
            X.append([c.score for c in bs]); y.append(MOODS.index(mood)); emo.append(em)
            n += 1
            if n % 500 == 0: print(n, "faces", skipped, flush=True)
            groups.append(f'{ETH[r["ethnicity"]]}|{GEN[r["gender"]]}')
            if a.limit and n >= a.limit: break
          if a.limit and n >= a.limit: break
        if a.limit and n >= a.limit: break
    np.savez_compressed(a.out, X=np.array(X, np.float32), y=np.array(y, np.int8), emotion=np.array(emo), group=np.array(groups), names=np.array(names), moods=np.array(MOODS))
    json.dump({"faces": n, "skipped": skipped}, open(a.out.replace(".npz", "_stats.json"), "w"), indent=2)
    print("done", n, skipped)

if __name__ == "__main__":
    main()
