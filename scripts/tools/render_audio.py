"""Original Crownfall score and procedural foley. Run from the repository root."""
from pathlib import Path
import json
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

ROOT = Path("assets/audio")
RATE = 44100
rng = np.random.default_rng(619)
manifest = {}


def noise(t, lo, hi):
    filt = butter(2, [lo, hi], fs=RATE, btype="bandpass", output="sos")
    x = sosfilt(filt, rng.normal(size=len(t)))
    return x / np.std(x)


def save(name, data, peak, loop=False):
    data = data * 10**(peak / 20) / np.max(np.abs(data))
    path = ROOT / (name + (".ogg" if loop else ".wav"))
    if loop:
        import subprocess
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE),
                        "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", str(path)],
                       input=data.astype("<f4").tobytes(), check=True)
    else:
        sf.write(path, data, RATE, subtype="PCM_16")
    check, rate = sf.read(path)
    assert rate == RATE and len(check) == len(data) and 0.001 < abs(check).max() < 0.99
    manifest[name] = dict(file=path.name, seconds=round(len(data)/RATE, 4),
                          channels=sf.info(path).channels, loop=loop, target_peak_dbfs=peak)


# Layers: offset, duration, starting/ending Hz, amplitude, texture.
def effect(name, peak, *layers):
    y = np.zeros(round(RATE * max(a+b for a,b,*_ in layers))+2)
    for at, dur, f, end, amp, kind in layers:
        t = np.arange(round(dur*RATE))/RATE
        u = t/dur
        phase = 2*np.pi*(f*t+(end-f)*t*u/2)
        env = (1-np.exp(-t*700))*np.exp(-5*u)*(1-u)
        if kind in ("air", "grain"):
            x = noise(t, f, end)
            if kind == "air":
                env = np.sin(np.pi*u)**2
        elif kind == "bell":
            x = np.sin(phase)+.32*np.sin(2.013*phase)+.13*np.sin(4.16*phase)
        else:
            x = np.tanh(1.6*np.sin(phase)+.23*np.sin(3*phase))
        i = round(at*RATE)
        y[i:i+len(t)] += amp*x*env
    save("sfx_"+name, y, peak)


effect("coin",-10,(0,.32,1318,1318,.7,"bell"),(.057,.46,1976,1976,.65,"bell"))
effect("build",-9,(0,.18,230,94,1,"wood"),(0,.12,550,4200,.4,"grain"),(.102,.27,335,125,.65,"wood"))
effect("hit",-7,(0,.25,190,52,1,"wood"),(0,.15,340,3900,.65,"grain"),(.023,.3,87,54,.5,"wood"))
effect("bow",-9,(0,.17,650,7200,.38,"air"),(.012,.27,510,176,.9,"wood"),(.02,.22,810,335,.35,"wood"))
effect("dodge",-11,(0,.26,220,1300,.55,"air"),(.03,.14,1700,5600,.18,"air"))
effect("evade",-10,(0,.15,2200,7800,.24,"air"),(.03,.32,988,1976,.58,"bell"))
effect("threat_windup",-8,(0,.46,115,282,.65,"wood"),(.065,.4,450,1410,.3,"air"),(.15,.32,297,580,.42,"wood"))
effect("threat_attack",-9,(0,.18,620,6900,.45,"grain"),(0,.36,950,840,.7,"bell"),(.01,.2,170,84,.9,"wood"))
effect("threat_defeat",-9,(0,.58,230,48,.8,"wood"),(.02,.46,180,1600,.35,"air"),(.09,.49,145,39,.8,"wood"))
effect("ward_pulse",-8,(0,.48,137,74,.8,"wood"),(0,.42,700,4500,.17,"air"),(.04,.78,659,659,.6,"bell"),(.1,.91,988,988,.4,"bell"))
for name, notes in dict(sunset=[494,330,220],night=[247,165,123],dawn=[392,494,659],
                        rest=[330,392,494],recruit=[494,659],crown=[659,988,880,1318]).items():
    effect(name,-12,*[(i*.143,1.26,n,n,.6,"bell") for i,n in enumerate(notes)])
effect("fire",-11,(0,.43,130,850,.75,"air"),(.02,.38,1500,6500,.3,"grain"))
effect("repair",-10,(0,.24,375,158,.8,"wood"),(.12,.29,474,180,.8,"wood"),(.12,.25,950,3100,.32,"grain"))
effect("step",-17,(0,.13,130,760,.6,"grain"),(.02,.11,1100,5100,.3,"air"),(.01,.11,121,74,.42,"wood"))
effect("breach",-8,(0,.72,120,41,1,"wood"),(.04,.56,90,1300,.65,"grain"),(.13,.32,160,81,.8,"wood"))
effect("swing",-12,(0,.165,520,3700,.7,"air"))
effect("storm",-11,(0,2.6,52,440,.8,"air"),(.45,1.8,85,3200,.41,"grain"))
effect("click",-14,(0,.11,825,635,.9,"wood"),(.018,.17,1318,1318,.33,"bell"))
effect("hover",-19,(0,.1,988,1046,.7,"bell"))
effect("error",-13,(0,.16,294,220,.6,"wood"),(.08,.2,220,165,.7,"wood"))


def note(y, at, seconds, midi, gain, pan, pad=False):
    t = np.arange(round(seconds*RATE))/RATE
    f = 440*2**((midi-69)/12)
    p = 2*np.pi*f*t
    if pad:
        x = (np.sin(p)+.47*np.sin(p*1.0025)+.16*np.sin(2*p))*np.sin(np.pi*t/seconds)**2
    else:
        x = (np.sin(p)+.36*np.sin(2.001*p)+.19*np.sin(3.01*p)*np.exp(-6*t))
        x *= (1-np.exp(-110*t))*np.exp(-4*t/seconds)*(1-t/seconds)
    i = round(at*RATE)
    y[i:i+len(t)] += gain*x[:,None]*np.sqrt([1-pan,pan])


# Sixteen bars of 6/8. Each score has its own progression, register and phrase.
scores = {
    "menu": ([45,41,48,43,45,41,38,40], [76,83,81,79,72,74,76,71]),
    "prologue": ([40,36,45,38,40,43,41,40], [71,76,74,67,64,71,69,66]),
    "shore": ([38,43,48,45,41,48,43,38], [69,76,74,72,67,71,64,62]),
    "day": ([48,43,45,40,41,48,38,43], [76,79,83,81,72,76,74,67]),
    "sunset": ([45,40,41,43,45,38,41,40], [71,76,72,69,64,67,62,59]),
    "night": ([40,36,38,40,35,36,38,40], [66,71,67,64,59,62,57,52]),
}
for name,(roots,melody) in scores.items():
    beat = 5/12
    y = np.zeros((48*RATE,2))
    for bar in range(16):
        root = roots[bar%8]
        at = 2.5*bar
        note(y,at,5,root,.33,.35,True)
        note(y,at+.19,4.8,root+7,.17,.66,True)
        if bar not in (3,7,14,15):
            for k,pitch in enumerate([root+12,root+19,root+24]):
                if name=="night" and k!=1:
                    continue
                note(y,at+beat*(k*1.5)+rng.uniform(.01,.05),1.9,pitch,.18,.23+.23*k)
        if bar%4 in (0,1,2):
            idx = (bar+bar//8*3)%8
            note(y,at+beat,3.1,melody[idx],.29,.55)
            if bar%4==1:
                note(y,at+beat*4,2.3,melody[(idx+1)%8],.21,.42)
    for delay in (.079,.173,.361,.592):
        n = round(delay*RATE)
        y[n:] += .17*y[:-n,::-1]
    y[:8*RATE] += y[40*RATE:]
    save("music_"+name,y[:40*RATE],-8,True)

for name in ("surf","forest","crickets"):
    t = np.arange(26*RATE)/RATE
    y = np.zeros((len(t),2))
    for ch in range(2):
        if name=="surf":
            swell = (.53+.34*np.sin(.89*t+ch*.27)+.12*np.sin(2.3*t))**2
            x = noise(t,95,570)*.34 + swell*noise(t,420,5200)
        elif name=="forest":
            x = noise(t,180,960)*.43 + noise(t,1300,5800)*(.21+.17*np.sin(1.3*t+ch))
            for at in (2.1+ch*6,14.3+ch*4):
                for k in range(3):
                    u = np.clip((t-at-.22*k)/.16,0,1)
                    x += .38*np.sin(np.pi*u)**2*np.sin(2*np.pi*(370*u+82*u*u))
        else:
            x = noise(t,185,710)*.28
            for k in range(4):
                x += .19*np.sin(2*np.pi*(2850+127*k+ch*42)*t)*np.maximum(0,np.sin((46+k*4)*t))**3*np.maximum(0,np.sin((2.5+k*.52)*t+ch))**2
        y[:,ch] = x
    fade = np.linspace(0,1,2*RATE)[:,None]
    y[:2*RATE] = fade*y[:2*RATE]+(1-fade)*y[24*RATE:]
    save("ambient_"+name,y[:24*RATE],-15,True)
P = Path("docs/audio")
P.mkdir(exist_ok=True)
(P/"assets.json").write_text(json.dumps(manifest,indent=2)+"\n")
