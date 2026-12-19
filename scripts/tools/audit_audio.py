"""Offline semantic audit with Earshot. Store predictions by SHA to reuse unchanged renders."""
import argparse
import json
import hashlib
from pathlib import Path

import numpy as np
from earshot import audio
from earshot.models import ast, clap

# Shared distractors expose confusion between broad acoustic families.
QUERIES = [
    "gentle orchestral fantasy music with flowing strings and a lyrical melody",
    "dark mysterious suspenseful instrumental music",
    "bright playful plucked harp and marimba music",
    "a solo acoustic piano playing slow notes",
    "a short magical sparkling musical chime",
    "a soft click or tap of a button",
    "an impact with a heavy thump",
    "metallic clanking and ringing",
    "a rustling swishing whoosh of air",
    "animal growling and roaring",
    "footsteps on grass and leaves",
    "a wooden hammer knocking on wood",
    "a thunderstorm with a loud crash",
    "ocean waves breaking on a beach",
    "birds singing in a windy forest",
    "crickets chirping at night",
    "a crackling fire",
    "people talking",
]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("model", choices=["ast", "clap"])
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    index = json.loads((args.root/"docs/audio/assets.json").read_text())
    report = json.loads(args.output.read_text()) if args.output.exists() else {}
    tagger = ast.get() if args.model == "ast" else clap.get()
    if args.model == "clap":
        reference = tagger.embed_text(QUERIES)
    for key, entry in index.items():
        path = args.root/"assets/audio"/entry["file"]
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        assert digest == entry["sha256"]
        if report.get(key, {}).get("sha256") == digest:
            continue
        x = audio.load(str(path), mono=True)
        if args.model == "ast":
            p = tagger.probs([x], reduce="mean", batch=2)[0]
            result = dict(top=tagger.top(p, k=5))
        else:
            vectors = tagger.embed_audio([x], batch=2, per_window=True)[0]
            vector = vectors.mean(axis=0)
            vector /= np.linalg.norm(vector)
            scores = reference @ vector
            result = dict(top=[[QUERIES[i], round(float(scores[i]), 4)]
                               for i in np.argsort(-scores)[:5]], windows=len(vectors))
            if key.startswith("music_"):
                result["embedding"] = vector.astype(float).round(6).tolist()
        report[key] = dict(sha256=digest, **result)
        temporary = args.output.with_suffix(".tmp")
        temporary.write_text(json.dumps(report, indent=2)+"\n")
        temporary.replace(args.output)
        print(key, result["top"][0], flush=True)


if __name__ == "__main__":
    main()
