# N6.20 audio foundation and original score

The work builds on N6.19. Keep its time signals, interpolated profiles, pause and silent restore. The generator now uses an independent noise source, stereo diffusion and harmonic modulation. A larger refill limit allows more recovery after slow frames. Measure CPU and underruns on target hardware before tuning further.

## Runtime

AudioManager owns two music players, two environmental players and three UI voices. `AudioManager.select("shore")` keeps `music_shore.ogg` global while fading out any previously active global environmental bed; `ambient_surf.ogg` is no longer played globally. Instead, `ForgottenShoreSession` owns a scene-local 2D spatial emitter (`SpatialSurfAmbience`, `AudioStreamPlayer2D`) attached to `WorldObjects/ShipwreckAnchor` (`x = -1350.0`), routed to the `Ambient` bus with looping `ambient_surf.ogg`, `SURF_AMBIENT_MAX_DISTANCE = 800.0`, and `SURF_AMBIENT_ATTENUATION = 1.5` (keeping the central camp at `x = 0` outside the audible radius). The emitter starts once on fresh or Continue session initialization, pauses/resumes with the SceneTree (`PROCESS_MODE_PAUSABLE`), and stops/releases cleanly in `_exit_tree()`. Scene-local ShoreFX keeps its anchor, with nine additional voices allocated on first use. A request replaces the oldest eligible voice at the lowest priority. The last 128 successful events remain available to tests. World and Combat feed SFX. UI remains active in pause. Settings store linear multipliers in user://settings.cfg. Master defaults to unity, Music -10 dB, Ambient -2 dB, SFX -3 dB, Combat 0 dB relative to SFX, World -3 dB relative to SFX and UI -6 dB.

## Earshot and SFX Kit revision

The current score replaces all six V2 music loops. It retains the original 25 effects and three stereo beds from the Earshot and SFX Kit revision. N6.19 continues to own the underlying atmospheric drone. A dedicated three-voice prologue pool follows scene lifetime.

## Chamber arrangements

The 32-bar arrangements include a contrasting middle eight. Parts wrap across the loop boundary and use the same short room response. The voices combine Earshot's learned instruments with its air, warm and string synthesizer patches. The score is instrumental.

| Track | Metre | BPM | Length | Arrangement |
| --- | --- | --- | --- | --- |
| Menu | 4/4 | 72 | 106.67 s | Piano states E–B–A–E, with harp and sustained inner parts entering gradually |
| Prologue | 3/4 | 60 | 96 s | Broken harp phrases over a low, slow-moving accompaniment |
| Shore | 3/4 | 84 | 68.57 s | Pizzicato and marimba alternate on dotted beats |
| Day | 4/4 | 78 | 98.46 s | Offset harp figures, piano melody and an airy sustained voice |
| Sunset | 3/4 | 64 | 90 s | Descending piano line and close string voicings |
| Night | 3/4 | 56 | 102.86 s | Low open fifths, isolated harp answers and sparse pulses |

Run `python scripts/tools/render_audio.py --music-only` to preserve all non-musical assets. Optional track names such as `--music-only day shore` limit the rebuild. Run measurements again after rendering.

## Sources and tools

- [Earshot](https://github.com/Leonxlnx/earshot) 1.0.0 by Leon Lin, MIT software. The supplied archive contains 922 design entries. The renderer uses 23 named foley and ambience designs plus its four learned instruments. Earshot documents CC0 or public-domain training sources. See the [instrument credits](instruments.json) exported from the package. The melodies and arrangements were written for this game.
- [SFX Kit by Wyzowl](https://github.com/wyzowl/sfx-kit) 1.0.0 contains 320 WAV files under CC0-1.0. The renderer verifies selected files against the supplied catalogue and uses its sync marks to trim the lead-in for interactive playback.
- The supplied Godot audio systems guide informed bus routing and voice reuse. The real-sound film workflow targets fixed timelines and was excluded from this event-driven game.

### Source archive reproducibility

Verified directly from the supplied GitHub ZIP archives (commit SHA embedded in each ZIP comment, archive SHA-256 computed locally):

| Archive | Repository URL | Immutable Revision (Commit SHA) | Immutable Archive URL | Size (bytes) | Archive SHA-256 |
| --- | --- | --- | --- | --- | --- |
| `earshot-main.zip` | `https://github.com/Leonxlnx/earshot` | `7a7f7c5c70d4a763a1eca4b3666af7c77e313f97` | `https://github.com/Leonxlnx/earshot/archive/7a7f7c5c70d4a763a1eca4b3666af7c77e313f97.zip` | `35960013` | `ea23f1524736a759d7f530ed5f9c71253f48c3da52d7b9d31eb6e72bbcede4b0` |
| `sfx-kit-main.zip` | `https://github.com/wyzowl/sfx-kit` | `92780e7ab0cdfb557497a988089c47f46e8c7412` | `https://github.com/wyzowl/sfx-kit/archive/92780e7ab0cdfb557497a988089c47f46e8c7412.zip` | `55451776` | `e72807f740b715b8c2a2c9f91b47d5aff114c0a2cd1b734d5cc8948494d173be` |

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

## Semantic audit

See [model predictions](model_audit.json) for the top five labels per model, keyed by asset and content hash. The previous music comes from b494557. Unchanged effects and environments have a single shared result. The live procedural drone and the combined game mix are outside this file audit.

Use Earshot 1.0 with torch 2.9.1, transformers 4.57.6 and librosa. The pinned safetensors weights are LAION larger_clap_general at 16c8cc3159a3c8a31e8ff5ef1f66b0d9ab3667db and MIT ast-finetuned-audioset-10-10-0.4593 at f826b80d28226b62986cc218e5cec390b1096902. Run from the project root with the same Earshot PYTHONPATH. Use separate output paths when changing model revisions or the query list.

```sh
python scripts/tools/audit_audio.py ast --output ast.json
python scripts/tools/audit_audio.py clap --output clap.json
```

AST averages independent class probabilities over 10.24-second windows. CLAP averages overlapping ten-second windows, normalizes the result and ranks 18 fixed text prompts by cosine similarity. A short event may be padded or repeated. Treat the labels as clues about timbre, especially for clips under a second. The prompts cover broad families and do not identify individual game mechanics. Human listening remains necessary for taste, cue readability and loop fatigue.

### V2 and chamber score comparison

Average pairwise CLAP cosine across the 15 pairs of tracks changed from 0.958 to 0.833. The six arrangements now have more distinct embeddings. This statistic cannot measure preference. The table shows the leading AST class and the closest CLAP prompt, shortened for readability. The raw results retain the full prompt text.

| Scene | AST before | AST after | CLAP before | CLAP after |
| --- | --- | --- | --- | --- |
| Menu | Harp | Music | Dark instrumental | Lyrical fantasy |
| Prologue | Harp | Music | Lyrical fantasy | Dark instrumental |
| Shore | Harp | Music | Dark instrumental | Lyrical fantasy |
| Day | Harp | Harp | Lyrical fantasy | Lyrical fantasy |
| Sunset | Harp | Music | Dark instrumental | Dark instrumental |
| Night | Music | Music | Dark instrumental | Dark instrumental |

CLAP matched all three ambience beds to their intended environments. The 25 short effects remain unchanged. Both models associate construction with knocking. The dodge and footstep labels disagree or have weak scores, so verify them against action timing in a play session before replacing them. All six new tracks measure between -25.5 and -25.0 LUFS integrated before bus gain.

## Validation and roadmap

The regression suite (`tests/test_audio_foundation.gd`, `tests/test_n620_spatial_surf_ambience.gd`, and `tests/test_n616_eldergrove_combat_audio.gd`) covers bus presence, overlap, missing IDs, priorities, reserved milestone voice protection under full 10-slot CRITICAL saturation, pause, rapid transitions, mute, release, `PauseMenu` single-click deduplication (`Esc` toggle, `Settings`, `Back`, and `Resume [Esc]` each produce exactly one `sfx_click`), Forgotten Shore spatial surf routing/ownership/lifecycle/Continue restoration (`music_shore` global, `ambient_surf` localized on `WorldObjects/ShipwreckAnchor` at `max_distance = 800.0`, `attenuation = 1.5`, `Ambient` bus; live `AudioEffectCapture` RMS when an active audio driver produces mix frames, or explicit configuration + listener-geometry verification on the headless `Dummy` driver), and exact Eldergrove combat event routing (active-encounter whiff → `sfx_swing` only; cooldown/inactive rejection → silent; confirmed non-lethal melee hit → `sfx_hit` only; confirmed lethal hit → `sfx_threat_defeat` only). Retain N6.16 through N6.19 for gameplay, phase continuity and restoration. Run Linux CI with the sandbox gate.

Listening QA remains open (N6.19/N6.20 ambient layering is intentionally left untouched until human listening QA completes). Manual desktop listening is still required to verify spatial surf audibility at `ShipwreckAnchor`, smooth fade while walking toward central camp, inaudibility at camp center, combined `music_shore` + spatial surf mix, pause/resume, Main Menu teardown, and Continue restoration. Compare warning audibility against Ward Pulse and damage on laptop speakers and headphones. Listen through at least two complete cycles and a Night Continue. Check loop seams, short transition interruptions, fatigue from repeating phrases, mono compatibility, pause levels and output headroom before changing gains. Future listening sessions can inform additional positional world cues and per-event variations.
