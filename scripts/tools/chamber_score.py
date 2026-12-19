"""Crownfall chamber score. Pulse positions are in quarter notes, pitches in MIDI."""
from functools import lru_cache

import numpy as np
import soxr
from scipy.signal import fftconvolve, butter, sosfilt
from earshot.synth import played, patches

RATE = 44100
# Chord voicings keep the inner parts close and allow the bass to move.
CHORDS = {
    "Am": (45, 60, 64, 69), "F": (41, 60, 65, 69), "C": (48, 60, 64, 67),
    "G": (43, 59, 62, 67), "Dm": (38, 57, 62, 65), "Em": (40, 59, 64, 67),
    "B": (35, 59, 62, 66), "D": (38, 57, 62, 66), "E": (40, 59, 64, 68),
    "As": (45, 59, 64, 69), "Cs": (48, 60, 62, 67), "Es": (40, 59, 64, 66),
}

# Tempo, metre, two harmonic sequences and two eight-bar phrases. The four
# pitches E B A E are stated by the crown and recalled in fragments elsewhere.
SCORES = {
    "menu": (72, 4, "Am F C G Dm Am F E", "C G Am Em F Dm As E",
             "64 71 69|76|74 72|67|65 69 72|71 69|65 64|",
             "76 79|74 71|72 71 69|67|69 72 76|77 74|71 69|68"),
    "prologue": (60, 3, "Em Cs As Es C Am B Es", "C D Em B C Am Es Es",
                 "|71 67|64||67 72|69|66 62|",
                 "76|74 69|71 67||72 71 67|64|66|"),
    "shore": (84, 3, "Dm C G Dm F C G As", "F G Dm C F Am Cs As",
              "69 72|76 74 72|71 67|65|69 72 77|76|74 71|",
              "77 76 72|71 74|69 65|67|69 72|76 72 69|67|64"),
    "day": (78, 4, "C G Am F C Dm G Cs", "Am Em F C Dm Am G C",
            "67 72 76|74 71|72 69||67 64|65 69 74|71 67|",
            "69 71 72|76 71|72 69|67|65 69|72 71 69|67 62|64"),
    "sunset": (64, 3, "As Em F C Dm Am G As", "F G Am Em Dm F E As",
               "71 69|67|65 69 72|67|65 62|64||",
               "72 69|71 67|64 69|67|65 64 62|60|59|"),
    "night": (56, 3, "Es Es C B Em D B Es", "B C Es D Em B Es Es",
              "||67 64|62||66|59|",
              "59 62|60||57|59 55|54|52|"),
}


@lru_cache(maxsize=80)
def tone(voice, midi, duration):
    if voice in ("air_pad", "string_pad", "warm_pad"):
        x = patches.play(voice, midi, vel=.54, dur=duration, r=1600+midi, dry=True, bright=-.24)
    else:
        x = played.note(voice, midi, energy=-.4, seed=720+midi, length=duration)
    x = soxr.resample(x, played.SR, RATE)
    return (x / max(abs(x).max(), 1e-8)).astype("float32")


def score(name, save):
    bpm, meter, a, b, phrase, answer = SCORES[name]
    beat = 60/bpm
    length = round(32*meter*beat*RATE)
    rng = np.random.default_rng(730+list(SCORES).index(name))
    mix = np.zeros((length+10*RATE, 2), dtype="float32")
    sources = set()

    def play(at, voice, pitch, gain, pan=.5, beats=2):
        sources.add(voice)
        x = tone(voice, pitch, round(beats*beat, 3))
        start = round((at*beat+rng.uniform(.003, .022))*RATE)
        level = gain*rng.uniform(.94, 1.06)
        mix[start:start+len(x)] += x*level*np.sqrt([1-pan, pan])

    for bar in range(32):
        part, k = divmod(bar, 8)
        pos = bar*meter
        cell = b if part in (1, 2) else a
        bass, low, mid, high = CHORDS[cell.split()[k]]
        strength = [0.82, 1, .6, .92][part] * (0.7 if k == 7 else 1)
        # Sustain follows the harmony without retriggering the whole triad.
        if name in ("night", "prologue"):
            play(pos, "warm_pad", bass+12, .115*strength, .42, 2.6)
            if k%2 == 0:
                play(pos, "air_pad", mid, .087*strength, .63, 3.4)
            if name == "night":
                if k in (0, 3, 4, 6):
                    play(pos+.5, "pizzicato", bass+12, .27, .33, .8)
                if part == 1 and k in (1, 5):
                    play(pos+2.5, "marimba", low, .11, .72)
            elif k != 7:
                play(pos, "upright_piano", bass+12, .29, .38, 3)
                if k%2:
                    play(pos+1.75, "harp", high, .19, .66)
        elif name == "shore":
            # Rocking compound rhythm, with a missing downbeat every fourth bar.
            if k%4 != 3:
                play(pos, "pizzicato", bass+12, .39, .36, 1)
                play(pos+1.5, "marimba", mid, .24, .66, 1)
            if part != 2:
                play(pos+.5, "harp", low, .22, .42)
                play(pos+2, "harp", high, .18, .63)
            if k%2 == 0:
                play(pos, "air_pad", high, .09, .65, 3.1)
        elif name == "day":
            play(pos, "harp", bass+12, .34, .35, 3)
            if part != 2 and k != 7:
                for j, pitch in enumerate([mid, high, low+12, high]):
                    play(pos+[.75, 1.25, 2.5, 3][j], "harp", pitch, .21-.02*j, .29+j*.1)
            if k not in (3, 7):
                play(pos+.4, "air_pad", mid, .09, .64, 3)
            if part in (1, 3):
                play(pos+2, "pizzicato", low, .17, .66, 1)
        elif name == "sunset":
            play(pos, "upright_piano", bass+12, .28, .38, 3)
            play(pos+.25, "string_pad", mid, .105*strength, .54, 2.7)
            if k not in (3, 7):
                play(pos+1, "harp", high, .18, .65)
                play(pos+2, "harp", low, .13, .34)
        else:
            play(pos, "upright_piano", bass+12, .34, .37, 3.8)
            play(pos+.5, "harp", mid, .22, .62)
            if k != 7:
                play(pos+2, "harp", high, .19, .68)
            if part or k >= 4:
                play(pos, "string_pad", low, .105*strength, .33, 3.8)
                play(pos+.2, "string_pad", mid, .084*strength, .64, 3.5)
            if part == 1:
                play(pos+3.5, "pizzicato", bass+12, .16, .4, .55)

        # The middle eight drop the tune, leaving a short answering figure.
        if part == 2:
            if k in (2, 5):
                play(pos+1, "harp", high+12, .18, .7, 3)
            continue
        notes = [int(n) for n in (answer if part == 1 else phrase).split("|")[k].split()]
        lead = {"menu":"upright_piano", "prologue":"harp", "day":"upright_piano",
                "shore":"harp", "sunset":"upright_piano", "night":"harp"}[name]
        times = {"shore":[0,1,1.5], "day":[.5,1.5,2], "night":[1,2.5],
                 "prologue":[.25,1.5,2], "sunset":[0,1.5,2.5], "menu":[0,1.5,2]}[name]
        for i, pitch in enumerate(notes):
            at = pos+times[i]
            play(at, lead, pitch, (.51-.065*i)*strength, .49, 2.45)
            if i == 0 and part in (1, 3) and name != "night":
                play(at, "air_pad", pitch, .079*strength, .57, 1.6)

    # A shared short room connects the close plucks to the sustained voices.
    t = np.arange(2*RATE)/RATE
    for ch in (0,1):
        impulse = rng.standard_normal(t.size)*np.exp(-3.2*t)*(t>.032)
        impulse /= np.linalg.norm(impulse)
        mix[:,ch] += .23*fftconvolve(mix[:,ch],impulse.astype('f'),mode='full')[:len(mix)]
    mix = sosfilt(butter(2, 48, fs=RATE, btype="highpass", output="sos"), mix, axis=0)
    mix[:10*RATE] += mix[length:]
    # Match the denser daylight and coastal arrangements to the other four loops.
    peak = {"day": -10.6, "shore": -9.9}.get(name, -8)
    save("music_"+name, mix[:length], peak, sorted(sources), True)
    print(name, length/RATE, flush=True)
