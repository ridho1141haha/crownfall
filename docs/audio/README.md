# N6.20 audio foundation and original score

The work builds on N6.19. Keep its time signals, interpolated profiles, pause and silent restore. The generator now uses an independent noise source, stereo diffusion and harmonic modulation. A larger refill limit allows more recovery after slow frames. Measure CPU and underruns on target hardware before tuning further.

## Runtime

AudioManager owns two music players, two environmental players and three UI voices. Scene-local ShoreFX keeps its anchor, with nine additional voices allocated on first use. A request replaces the oldest eligible voice at the lowest priority. The last 128 successful events remain available to tests. World and Combat feed SFX. UI remains active in pause. Settings store linear multipliers in user://settings.cfg. Master defaults to unity, Music -10 dB, Ambient -2 dB, SFX -3 dB, Combat 0 dB relative to SFX, World -3 dB relative to SFX and UI -6 dB.

## Earshot and SFX Kit revision

All 34 audio files were rebuilt. Each score uses 32 bars of 3/4 with a varied reprise, soft attacks, stereo reflections and tails wrapped at the bar line. The opening E–B–A–E phrase also accompanies the crown. Menu, prologue, coast, daylight, sunset and night run for 80, 96, 72, 76.8, 90 and 96 seconds respectively. The forest, surf and cricket layers use pairs of 32-second seamless beds. N6.19 continues to own the underlying atmospheric drone. A dedicated three-voice prologue pool follows scene lifetime.

## Sources and tools

- [Earshot](https://github.com/Leonxlnx/earshot) 1.0.0 by Leon Lin, MIT software. The supplied archive contains 922 design entries. The renderer uses 23 named foley and ambience designs plus its four learned instruments. Earshot documents CC0 or public-domain training sources. See the [instrument credits](instruments.json) exported from the package. The melodies and arrangements were written for this game.
- [SFX Kit by Wyzowl](https://github.com/wyzowl/sfx-kit) 1.0.0 contains 320 WAV files under CC0-1.0. The renderer verifies selected files against the supplied catalogue and uses its sync marks to trim the lead-in for interactive playback.
- The supplied Godot audio systems guide informed bus routing and voice reuse. The real-sound film workflow targets fixed timelines and was excluded from this event-driven game.

The [manifest](assets.json) records sources, filenames, durations, channel counts, peaks and SHA-256. Slash-separated IDs refer to Earshot designs, instrument names with optional MIDI numbers refer to Earshot notes, and other effect sources are SFX Kit IDs. The runtime requires only the bundled 44.1 kHz mono PCM16 effects and stereo Vorbis loops. Python and the source archives are offline tools.

## Rebuild

Extract the two supplied archives outside the repo. Set PYTHONPATH to the earshot-main directory and KIT to the sfx-kit-main directory. Use Python 3.12 with FFmpeg and libvorbis on PATH. Run in a clean worktree. Rendering replaces the complete bank and refreshes the manifest. Leave CF_CACHE unset for fresh takes. Avoid the legacy placeholder script.

```sh
python -m pip install numpy scipy soundfile soxr numba
python scripts/tools/render_audio.py
python scripts/tools/measure_audio.py
python tests/check_audio.py
godot --headless --import
bash tests/run_all.sh
```

[Decoded asset measurements](measurements.json) use Earshot light mode. LUFS may be unavailable for clips shorter than a measurement block. They describe individual assets before Godot gain and pitch changes. Human review of loop transitions and the combined mix remains pending.

## Validation and roadmap

The new regression covers bus presence, overlap, missing IDs, priorities, pause, rapid transitions, mute and release. Retain N6.16 through N6.19 for gameplay, phase continuity and restoration. Run Linux CI with the sandbox gate.

Listening QA remains open. Compare warning audibility against Ward Pulse and damage on laptop speakers and headphones. Listen through at least two complete cycles and a Night Continue. Check loop seams, short transition interruptions, fatigue from repeating phrases, mono compatibility, pause levels and output headroom before changing gains. Next steps are longer score arrangements, randomized environmental calls, positional world cues and per-event variations.
