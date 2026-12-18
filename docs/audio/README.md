# N6.20 audio foundation and original score

The work builds on N6.19. Keep its time signals, interpolated profiles, pause and silent restore. The generator now uses an independent noise source, stereo diffusion and harmonic modulation. A larger refill limit allows more recovery after slow frames. Measure CPU and underruns on target hardware before tuning further.

## Runtime

AudioManager owns two music players, two environmental players and three UI voices. Scene-local ShoreFX keeps its anchor, with nine additional voices allocated on first use. A request replaces the oldest eligible voice at the lowest priority. The last 128 successful events remain available to tests. World and Combat feed SFX. UI remains active in pause. Settings store linear multipliers in user://settings.cfg. Master defaults to unity, Music -10 dB, Ambient -2 dB, SFX -3 dB, Combat 0 dB relative to SFX, World -3 dB relative to SFX and UI -6 dB.

Menu, prologue, shore and the three Eldergrove phases use six original 16-bar scores in 6/8. Two-second fades overlap outgoing and incoming loops. Surf, canopy with birds and crickets provide stereo beds. Existing phase cues, damage, windup, dodge, evade, bow, defeat, construction, gold and Ward Pulse have replacement masters. New cues cover footsteps, melee, camp damage, rest, dawn, repair, recruitment, fire, crown awakening, shipwreck and interface feedback. Combat and world effects are still non-positional.

## Asset provenance and rendering

All 34 assets are original synthesis from scripts/tools/render_audio.py with no external samples. No separate third-party sample licenses are required. Distribution terms follow the rights holder's decision. See [manifest](assets.json) for IDs, paths, duration, channel count, loop flags and source peak targets. All samples use 44100 Hz. Effects are PCM16 mono with shaped transients. Loops are stereo Vorbis quality 5 with overlapping tails, so PCM bit depth does not apply. Godot enables looping on load.

Run the following from the repository root in a clean worktree with FFmpeg including libvorbis on PATH. Rendering replaces the entire bank. Do not use the legacy placeholder generator.

```sh
uv run --python 3.12 --with numpy --with scipy --with soundfile python scripts/tools/render_audio.py
python tests/check_audio.py
godot --headless --import
bash tests/run_all.sh
```

## Validation and roadmap

The new regression covers bus presence, overlap, missing IDs, priorities, pause, rapid transitions, mute and release. Retain N6.16 through N6.19 for gameplay, phase continuity and restoration. Run Linux CI with the sandbox gate.

Listening QA remains open. Compare warning audibility against Ward Pulse and damage on laptop speakers and headphones. Listen through at least two complete cycles and a Night Continue. Check loop seams, short transition interruptions, fatigue from repeating phrases, mono compatibility, pause levels and output headroom before changing gains. Next steps are longer score arrangements, randomized environmental calls, positional world cues and per-event variations.
