"""Fail closed on missing, malformed or silent audio before CI import."""
from pathlib import Path
import hashlib
import json
import wave

assets = json.loads(Path("docs/audio/assets.json").read_text())
assert len(assets) == 34
for key, entry in assets.items():
    path = Path("assets/audio") / entry["file"]
    assert path.stem == key and path.stat().st_size > 4096, path
    assert entry["sources"] and hashlib.sha256(path.read_bytes()).hexdigest() == entry["sha256"], path
    if entry["loop"]:
        assert path.read_bytes().startswith(b"OggS"), path
    else:
        with wave.open(str(path)) as stream:
            assert (stream.getframerate(), stream.getnchannels(), stream.getsampwidth()) == (44100, 1, 2)
            assert any(stream.readframes(stream.getnframes())), path
print("PASS: audio manifest", len(assets))
