"""Objective QC of decoded game assets using Earshot. No listening model required."""
import json
from pathlib import Path

from earshot.features import measure

reports = {}
for name, item in json.loads(Path("docs/audio/assets.json").read_text()).items():
    stats = measure(str(Path("assets/audio")/item["file"]), light=True)
    reports[name] = {k: stats.get(k) for k in ("duration", "peak_dbfs", "true_peak_dbtp", "lufs",
                                              "clipped_samples", "digital_silence_frac", "dc")}
    assert stats["clipped_samples"] == 0 and stats["peak_dbfs"] < -1, name
    assert stats["digital_silence_frac"] < .5, name
    print(name, stats["peak_dbfs"], stats.get("lufs"))
Path("docs/audio/measurements.json").write_text(json.dumps(reports, indent=2)+"\n")
