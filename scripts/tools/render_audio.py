"""Render from Earshot 1.0 and SFX Kit 1.0. See docs/audio/README.md."""
import hashlib
import json
import os
from functools import lru_cache
from pathlib import Path
import subprocess
import tempfile

import numpy as np
import soundfile as sf
import soxr
from scipy.signal import fftconvolve
from earshot.make import make
from earshot.synth import played

RATE = 44100
ROOT = Path("assets/audio")
KIT = Path(os.environ["KIT"])
bank = {r["id"]: r for r in json.loads((KIT/"sounds.json").read_text(encoding="utf8"))["sounds"]}
cache = Path(os.environ.get("CF_CACHE", tempfile.mkdtemp()))
cache.mkdir(exist_ok=True)
manifest = {}
rng = np.random.default_rng(620)
takes = {}
beds = ["waves/sand", "waves/rocks", "wind/trees", "forest/morning", "night/crickets", "wind/open"]
foley = ["hammer/nail", "hit/wood", "punch/body", "bow/shot", "cloth/rustle", "sword/swing",
         "bear/growl", "clash/sword", "break/crate", "fire/whoosh", "step/leaves", "thunder/crack",
         "thunder/roll", "sword/draw", "step/grass", "ice/crack", "owl/hoot"]
for index, design in enumerate(foley + beds):
    path = cache/(design.replace("/", "_")+".wav")
    if not path.exists():
        opts = dict(dur=32, loop=True) if design in beds else {}
        result = make(sound=design, seed=620+index, out=str(path), sr=RATE, mono=design not in beds, **opts)
        print(result["summary"].splitlines()[0])
    x, sr = sf.read(path, always_2d=True)
    assert sr == RATE
    takes[design] = x


def save(name, data, peak, sources, loop=False):
    data = data * 10**(peak / 20) / np.max(np.abs(data))
    path = ROOT / (name + (".ogg" if loop else ".wav"))
    if loop:
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE),
                        "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", str(path)],
                       input=data.astype("<f4").tobytes(), check=True)
    else:
        sf.write(path, data, RATE, subtype="PCM_16")
    check, rate = sf.read(path)
    assert rate == RATE and len(check) == len(data) and 0.001 < abs(check).max() < 0.99
    manifest[name] = dict(sources=sources, sha256=hashlib.sha256(path.read_bytes()).hexdigest(), file=path.name, seconds=round(len(data)/RATE, 4),
                          channels=sf.info(path).channels, loop=loop, target_peak_dbfs=peak)




def edge(x, attack=.003, release=.045):
    x = x.copy()
    for reverse, seconds in [(False, attack), (True, release)]:
        n = min(len(x), round(RATE*seconds))
        view = x[::-1] if reverse else x
        view[:n] *= np.linspace(0, 1, n).reshape((n,)+(1,)*(x.ndim-1))
    return x


def unit(x):
    return x / max(1e-7, np.max(abs(x)))


@lru_cache(None)
def note(voice, midi):
    x = played.note(voice, midi, energy=-.38, seed=620+midi, length=3.8)
    return unit(soxr.resample(x, played.SR, RATE))


def source(key):
    if key in takes:
        x = takes[key].mean(axis=1)
        at = np.argmax(abs(x))/RATE
    elif ":" in key:
        voice, midi = key.split(":")
        return note(voice, int(midi)).mean(axis=1)
    else:
        row = bank[key]
        path = KIT/row["file"]
        assert hashlib.sha256(path.read_bytes()).hexdigest() == row["sha256"]
        raw, sr = sf.read(path, always_2d=True)
        x = soxr.resample(raw.mean(axis=1), sr, RATE)
        at = row["sync"]["at"]
    # Interactive cues cannot start before the action. Keep a short lead-in.
    return x[max(0, round((at-.033)*RATE)):]


def effect(name, peak, seconds, *layers):
    mix = np.zeros(round(seconds*RATE))
    for key, offset, gain, speed in layers:
        x = soxr.resample(source(key), RATE*speed, RATE)
        i = round(offset*RATE)
        x = edge(x[:len(mix)-i], .001, min(.12, seconds*.25))
        mix[i:i+len(x)] += unit(x)*gain
    save("sfx_"+name, edge(mix,.001,.028), peak, [l[0] for l in layers])


effect("coin",-10,.48,("money-coin-drop",0,1,1.14),("harp:83",.04,.42,1))
effect("build",-9,.55,("hammer/nail",0,1,.88),("hit/wood",.19,.74,.81))
effect("hit",-7,.39,("punch/body",0,1,.92),("impact-heavy-firm",.009,.68,.93))
effect("bow",-10,.27,("bow/shot",0,1,1),("whoosh-fast-soft",.038,.29,1.22))
effect("dodge",-10,.29,("cloth/rustle",0,1,1.38),("whoosh-fast-medium",.016,.64,1.18))
effect("evade",-11,.48,("whoosh-fast-soft",0,.57,1.3),("shimmer-short-soft",.02,.54,1.21))
effect("threat_windup",-8,.57,("bear/growl",0,.54,1.09),("sword/draw",.03,.86,1.18))
effect("threat_attack",-9,.61,("clash/sword",0,1,.86),("impact-medium-firm",0,.52,1))
effect("threat_defeat",-9,.81,("bear/growl",0,.64,.72),("impact-heavy-hard",.1,.98,.81),("ice/crack",.16,.32,.72))
effect("ward_pulse",-9,1.26,("impact-deep-soft",0,.85,1.11),("harp:64",0,.62,1),("harp:71",.065,.58,1),("shimmer-medium-soft",.09,.44,.88))
effect("fire",-10,.86,("fire/whoosh",0,1,1.1),("ice/crack",0,.18,1.4))
effect("repair",-10,.54,("hit/wood",0,.74,1.1),("hammer/nail",.135,1,1.18))
effect("step",-17,.34,("step/grass",0,.8,1),("step/leaves",0,.64,1.08))
effect("breach",-8,1.15,("break/crate",0,1,.81),("impact-deep-hard",.015,.86,.87))
effect("swing",-11,.36,("sword/swing",0,1,1.08),("cloth/rustle",.015,.22,1.35))
effect("storm",-10,3.6,("thunder/crack",0,.72,1),("break/crate",.06,.67,.73),("thunder/roll",.13,.6,1))
effect("click",-14,.14,("click-latch-soft",0,.8,1.3),("marimba:72",0,.33,1))
effect("hover",-19,.105,("click-hover-soft",0,1,.91),("marimba:76",.003,.21,1))
effect("error",-14,.36,("notification-failure-knock",0,1,.94),("marimba:50",.05,.38,1))
for event, voice, pitches, gap in [
    ("sunset","upright_piano",[71,64,57],.23), ("night","pizzicato",[64,59,52],.21),
    ("dawn","harp",[60,67,71,76],.135), ("rest","upright_piano",[57,64,67],.18),
    ("recruit","marimba",[64,67,74],.09), ("crown","harp",[64,71,69,76],.19)]:
    effect(event,-12,1.95,*[(f"{voice}:{m}",i*gap,1-.09*i,1) for i,m in enumerate(pitches)])
print("Effects complete")


# Eight-bar harmonic cells. A second phrase answers the opening crown motif,
# followed by a stripped-back interlude and a varied return.
scores = {
    "menu": (72,"upright_piano",[45,53,48,55,50,45,53,52],[64,71,69,76,74,72,67,64]),
    "prologue": (60,"harp",[52,48,50,47,45,48,47,52],[71,66,67,64,59,62,60,59]),
    "shore": (80,"marimba",[50,55,48,53,50,45,48,55],[69,72,76,74,67,69,64,62]),
    "day": (75,"harp",[48,55,45,52,53,48,50,55],[67,76,74,72,71,67,64,69]),
    "sunset": (64,"upright_piano",[45,52,55,50,53,48,47,45],[71,69,64,67,62,64,60,59]),
    "night": (60,"pizzicato",[52,47,48,50,52,55,47,52],[59,66,64,62,55,59,54,52]),
}


def score(name,bpm,lead,roots,melody):
    beat = 60/bpm
    length = round(96*beat*RATE)
    mix = np.zeros((length+5*RATE,2),dtype=np.float32)

    def place(at, voice, pitch, gain, pan):
        x = note(voice,pitch)
        start = round((at*beat+rng.uniform(.004,.028))*RATE)
        mix[start:start+len(x)] += x * gain * np.sqrt([1-pan,pan])

    for bar in range(32):
        section, k = divmod(bar,8)
        at = bar*3
        root = roots[k]
        if k != 7 or section == 3:
            place(at, "upright_piano", root, .42,.46)
        if section != 2 and k not in (3,7):
            place(at+.5, "harp", root+7,.21,.27)
            place(at+1.5, "pizzicato", root+12,.15,.72)
        if section in (1,3) and name not in ("night","prologue"):
            place(at+2.25, "harp", root+19,.17,.62)
        if k in (3,6,7) or (section==2 and k!=4):
            continue
        offset = [0,3,6,0][section]
        m = melody[(k+offset)%8]
        place(at+[0,.5,1,.25][section],lead,m,.48,.52)
        if k in (0,4) and name!="night":
            place(at+1.75,lead,melody[(k+offset+1)%8],.32,.43)
        if section==3 and k in (1,5):
            place(at+2,"harp",m+12,.18,.65)

    # Early reflections and diffuse tail. Wrap all ringing voices at the bar line.
    t = np.arange(2*RATE)/RATE
    for ch in (0,1):
        impulse = rng.standard_normal(t.size)*np.exp(-4*t)*(t>.032)
        impulse /= np.linalg.norm(impulse)
        mix[:,ch] += .26*fftconvolve(mix[:,ch],impulse.astype('f'),mode='full')[:len(mix)]
    mix[:5*RATE] += mix[length:]
    save("music_"+name,mix[:length],-8,sorted({lead,"harp","upright_piano","pizzicato"}),True)
    print(name, length/RATE)


for name, params in scores.items():
    score(name,*params)

for name, a, b, ratio in [("surf","waves/sand","waves/rocks",.42),
                           ("forest","wind/trees","forest/morning",.7),
                           ("crickets","night/crickets","wind/open",.31)]:
    x,y = takes[a], takes[b]
    mix = unit(x)+ratio*unit(np.roll(y[:,::-1],7*RATE,axis=0))
    if mix.shape[1]==1:
        mix = np.column_stack([mix,np.roll(mix,5*RATE,axis=0)])
    sources = [a,b]
    if name=="crickets":
        call = takes["owl/hoot"].mean(axis=1)
        mix[18*RATE:18*RATE+len(call)] += unit(call)[:,None]*[.12,.06]
        sources.append("owl/hoot")
    save("ambient_"+name,mix,-14,sources,True)

docs = Path("docs/audio")
(docs/"assets.json").write_text(json.dumps(manifest,indent=2)+"\n")
credits = {v:played.credit(v) for v in played.instruments()}
(docs/"instruments.json").write_text(json.dumps(credits,indent=2)+"\n")
