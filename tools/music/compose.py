"""Composes the game's music and writes one WAV per track.

Everything is synthesized here from the notes below: no samples, nothing downloaded.
Needs numpy and scipy. To rebuild the tracks the game plays, see assets/music/README.md.

    python tools/music/compose.py OUT_DIR [track ...]

Sounds are added into a circular buffer (anything past the end wraps to the start)
and the reverb is circular too, so every track loops without a seam.
"""
import sys
import zlib
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 32000
STEPS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(note):
    """'Bb3' -> frequency"""
    semis = STEPS[note[0]] + note.count("#") - note[1:].count("b")
    return 440.0 * 2 ** ((semis + 12 * (int(note[-1]) + 1) - 69) / 12)


def tone_time(seconds):
    return np.arange(int(seconds * SR)) / SR


def fade(sig, attack, release):
    a, r = max(1, int(attack * SR)), max(1, int(release * SR))
    a, r = min(a, len(sig)), min(r, len(sig))
    sig[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    sig[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return sig


# --- Instruments: each returns a mono signal ---------------------------------

def lute(f, dur, rng, bright=1.0):
    """Plucked gut string: each partial dies away faster than the one below it"""
    t = tone_time(max(1.2, dur) + 1.2)
    out = np.zeros_like(t)
    for n in range(1, 15):
        fn = f * n * np.sqrt(1 + 0.00012 * n * n)
        if fn > SR * 0.42:
            break
        amp = abs(np.sin(np.pi * n * 0.21)) / n ** (1.25 / bright)
        out += amp * np.exp(-t * (1.3 + 0.55 * n + f / 500)) * np.sin(2 * np.pi * fn * t + rng.uniform(0, 0.4))
    pick = rng.standard_normal(len(t)) * np.exp(-t * 260) * 0.12
    return fade(out + pick, 0.002, 0.25)


def harp(f, dur, rng):
    return lute(f, dur + 1.5, rng, 0.7)


def viol(f, dur, rng):
    """Bowed strings: three slightly detuned players, dark tone"""
    t = tone_time(dur + 0.7)
    out = np.zeros_like(t)
    for detune in (-0.0022, 0.0004, 0.0027):
        vib = 0.0028 * np.sin(2 * np.pi * rng.uniform(4.6, 5.4) * t + rng.uniform(0, 6)) * np.minimum(1, t / 0.9)
        phase = 2 * np.pi * np.cumsum(f * (1 + detune + vib)) / SR
        for n in range(1, 13):
            if f * n > 5200:
                break
            out += np.sin(n * phase + rng.uniform(0, 6)) / n ** 1.45 / (1 + (f * n / 1900) ** 2)
    return fade(out / 3, min(0.35, dur * 0.35), 0.7)


def choir(f, dur, rng):
    """Voices on 'ah': harmonics shaped by vowel resonances"""
    t = tone_time(dur + 1.6)
    out = np.zeros_like(t)
    for detune in (-0.004, -0.0012, 0.0016, 0.0042):
        vib = 0.004 * np.sin(2 * np.pi * rng.uniform(4.4, 5.8) * t + rng.uniform(0, 6))
        phase = 2 * np.pi * np.cumsum(f * (1 + detune + vib)) / SR
        for n in range(1, 22):
            fn = f * n
            if fn > 3600:
                break
            vowel = (np.exp(-((fn - 620) / 260) ** 2) + 0.55 * np.exp(-((fn - 1050) / 260) ** 2)
                     + 0.16 * np.exp(-((fn - 2600) / 420) ** 2) + 0.13)
            out += vowel * np.sin(n * phase + rng.uniform(0, 6)) / n ** 0.75
    return fade(out / 4, min(1.1, dur * 0.45), 1.6)


def recorder(f, dur, rng):
    t = tone_time(dur + 0.15)
    vib = 0.0045 * np.sin(2 * np.pi * 4.9 * t) * np.clip((t - 0.25) / 0.6, 0, 1)
    phase = 2 * np.pi * np.cumsum(f * (1 + vib)) / SR
    out = np.sin(phase) + 0.16 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase) + 0.03 * np.sin(5 * phase)
    sos = butter(2, [min(f * 0.9, 9000), min(f * 3.2, 14000)], "band", fs=SR, output="sos")
    out += 0.05 * sosfilt(sos, rng.standard_normal(len(t)))
    return fade(out, 0.06, 0.14)


def bell(f, dur, rng):
    t = tone_time(6.5)
    out = np.zeros_like(t)
    for ratio, amp, decay in ((0.5, 0.5, 0.45), (1, 1, 0.7), (1.19, 0.55, 0.95), (1.5, 0.35, 1.2),
                              (2, 0.6, 1.1), (2.52, 0.25, 2.0), (3.01, 0.2, 2.6), (4.1, 0.12, 4.0)):
        out += amp * np.exp(-t * decay) * np.sin(2 * np.pi * f * ratio * t + rng.uniform(0, 6))
    return fade(out, 0.004, 1.5)


def bell_backward(f, dur, rng):
    """The bells of Ashby: the ring swells up out of nothing and stops dead"""
    ring = bell(f, dur, rng)[: int(2.6 * SR)]
    return fade(ring[::-1].copy(), 0.4, 0.03)


def drum(f, dur, rng):
    """Frame drum"""
    t = tone_time(0.9)
    phase = 2 * np.pi * np.cumsum(f * (1 + 0.9 * np.exp(-t * 38))) / SR
    skin = np.sin(phase) * np.exp(-t * 7.5) + 0.35 * np.sin(1.6 * phase) * np.exp(-t * 14)
    sos = butter(2, [250, 2600], "band", fs=SR, output="sos")
    return fade(skin + 0.45 * sosfilt(sos, rng.standard_normal(len(t))) * np.exp(-t * 55), 0.001, 0.2)


def tick(f, dur, rng):
    """Edge of the drum / dry rattle"""
    t = tone_time(0.16)
    sos = butter(2, [1800, 7000], "band", fs=SR, output="sos")
    return fade(sosfilt(sos, rng.standard_normal(len(t))) * np.exp(-t * 48), 0.001, 0.04)


# --- Track -------------------------------------------------------------------

class Track:
    def __init__(self, name, bpm, beats, reverb=2.6):
        self.beat = 60.0 / bpm
        self.beats = beats
        self.n = int(round(beats * self.beat * SR))
        self.dry = np.zeros((self.n, 2))
        self.wet = np.zeros((self.n, 2))
        self.reverb = reverb
        self.rng = np.random.default_rng(zlib.crc32(name.encode()))

    def note(self, inst, pitch, at, dur, gain, pan=0.0, send=0.35):
        f = hz(pitch) if isinstance(pitch, str) else pitch
        sig = inst(f, dur * self.beat, self.rng) * gain
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        human = self.rng.uniform(0, 0.008)
        start = int(((at % self.beats) * self.beat + human) * SR)
        i = 0
        while i < len(sig):   # wrap around the loop point
            pos = (start + i) % self.n
            k = min(len(sig) - i, self.n - pos)
            chunk = sig[i:i + k, None] * np.array([left, right])
            self.dry[pos:pos + k] += chunk * (1 - send * 0.5)
            self.wet[pos:pos + k] += chunk * send
            i += k

    def line(self, inst, text, at, gain, pan=0.0, send=0.35, legato=1.0):
        """'D4:1 -:1 F4:2' = pitch:beats, '-' is a rest. Returns the beat it ends on."""
        for word in text.split():
            pitch, dur = word.split(":")
            dur = float(dur)
            if pitch != "-":
                self.note(inst, pitch, at, dur * legato, gain * self.rng.uniform(0.9, 1.05), pan, send)
            at += dur
        return at

    def chord(self, inst, pitches, at, dur, gain, spread=0.5, send=0.5):
        pitches = pitches.split()
        for i, p in enumerate(pitches):
            pan = spread * (2 * i / max(1, len(pitches) - 1) - 1)
            self.note(inst, p, at, dur, gain, pan, send)

    def arpeggio(self, inst, pitches, at, step, count, gain, pan=0.0, send=0.35):
        pitches = pitches.split()
        for i in range(count):
            accent = 1.0 if i % len(pitches) == 0 else 0.72
            self.note(inst, pitches[i % len(pitches)], at + i * step, step, gain * accent * self.rng.uniform(0.88, 1.05), pan, send)

    def render(self, loudness):
        t = np.arange(min(self.n, int(self.reverb * 1.5 * SR))) / SR
        ir = self.rng.standard_normal((len(t), 2)) * np.exp(-6.9 * t / self.reverb)[:, None]
        ir[: int(0.018 * SR)] = 0
        ir = sosfilt(butter(1, 2600, fs=SR, output="sos"), ir, axis=0)
        ir /= np.sqrt((ir ** 2).sum(axis=0))
        room = np.fft.irfft(np.fft.rfft(self.wet, axis=0) * np.fft.rfft(ir, self.n, axis=0), self.n, axis=0)
        mix = self.dry + room * 0.9
        spectrum = np.fft.rfft(mix, axis=0)      # remove rumble, circularly
        freqs = np.fft.rfftfreq(self.n, 1 / SR)
        spectrum *= (freqs ** 2 / (freqs ** 2 + 38.0 ** 2))[:, None]
        mix = np.fft.irfft(spectrum, self.n, axis=0)
        mix *= 10 ** (loudness / 20) / np.sqrt((mix ** 2).mean())
        return np.tanh(mix / 0.85) * 0.85


# --- The tracks ----------------------------------------------------------------
# One melody, the ember theme (D A G F ...), runs through all of them.

EMBER = "D4:2 A4:3 G4:1 F4:2 E4:1 F4:1 D4:4 -:2"
EMBER_ANSWER = "D4:2 A4:2 C5:2 Bb4:1 A4:1 G4:2 A4:4 -:2"


def embers():
    """Title and prologue: wide, slow, a light going out over the hills"""
    t = Track("embers", 62, 64, 4.5)
    chords = ["D3 A3 D4 F4", "Bb2 F3 Bb3 D4", "F3 A3 C4 F4", "C3 G3 C4 E4",
              "D3 A3 D4 F4", "G2 D3 Bb3 D4", "A2 E3 A3 D4", "D3 A3 D4 A4"] * 2
    for i, c in enumerate(chords):
        at = i * 4
        t.chord(choir, c, at, 4, 0.05 if i < 8 else 0.065, 0.6, 0.6)
        low = c.split()
        t.arpeggio(harp, " ".join([low[0], low[1], low[2], low[3], low[2], low[1]]), at + 0.5, 0.5, 6, 0.085, -0.3, 0.5)
    for b in range(0, 64, 8):
        t.note(viol, "D2", b, 8, 0.11, 0, 0.3)
    t.line(recorder, EMBER + " " + EMBER_ANSWER, 32, 0.075, 0.25, 0.6, 0.95)
    t.line(viol, "D3:4 Bb2:4 F3:4 C3:4 D3:4 G2:4 A2:4 D3:4", 32, 0.07, 0.35, 0.4)
    for b in (0, 32):
        t.note(drum, 48.0, b, 1, 0.22, 0, 0.7)
    return t, -21


def ditch_road():
    """A tired walk along a bad road"""
    t = Track("ditch_road", 80, 96, 2.0)
    bars = ["D3 A3 D4 F4", "D3 A3 D4 E4", "C3 G3 C4 E4", "D3 A3 D4 F4",
            "F3 C4 F4 A4", "C3 G3 C4 E4", "G2 D3 B3 D4", "D3 A3 D4 F4"] * 3
    for i, c in enumerate(bars):
        p = c.split()
        t.arpeggio(lute, " ".join([p[0], p[2], p[1], p[3], p[2], p[1], p[3], p[2]]), i * 4, 0.5, 8, 0.15, -0.25, 0.25)
        t.note(drum, 72.0, i * 4, 1, 0.16, 0.05, 0.25)
        t.note(drum, 88.0, i * 4 + 2.5, 1, 0.08, 0.1, 0.25)
        for off in (1, 3):
            t.note(tick, 1.0, i * 4 + off, 1, 0.045, 0.3, 0.2)
    tune = ("D4:1.5 E4:0.5 F4:1 A4:1 G4:2 E4:2 C4:1.5 D4:0.5 E4:1 G4:1 F4:1 E4:1 D4:2 "
            "A4:1.5 G4:0.5 A4:1 C5:1 G4:2 E4:2 D4:1 G4:1 F4:0.5 E4:0.5 D4:1 D4:3 -:1")
    t.line(recorder, tune, 32, 0.085, 0.3, 0.4, 0.92)
    for i, p in enumerate(["D3", "D3", "C3", "D3", "F3", "C3", "G2", "D3"] * 2):
        t.note(viol, p, 32 + i * 4, 4, 0.075, 0.1, 0.35)
    t.line(viol, "D4:6 C4:2 C4:4 D4:4 F4:4 E4:4 D4:4 D4:4", 64, 0.06, 0.4, 0.45)
    return t, -22


def ashby():
    """A village with nobody in the street. In three, with holes in it."""
    t = Track("ashby", 69, 96, 3.0)
    bars = ["A2 E3 A3 C4", "A2 E3 B3 C4", "F2 C3 A3 C4", "E2 B2 G#3 B3",
            "A2 E3 A3 C4", "D3 A3 D4 F4", "B2 F3 A3 D4", "E2 B2 E3 B3"] * 4
    for i, c in enumerate(bars):
        p = c.split()
        at = i * 3
        t.note(lute, p[0], at, 2, 0.17, -0.2, 0.35)
        t.note(lute, p[2], at + 1, 1, 0.1, -0.15, 0.35)
        if i % 4 != 3:
            t.note(lute, p[3], at + 2, 1, 0.1, -0.1, 0.35)
    for start in (24, 72):
        t.line(viol, "E4:3 C4:2 B3:1 A3:3 G#3:3 A3:2 C4:1 F4:3 D4:2 B3:1 E4:3", start, 0.075, 0.3, 0.45)
    t.line(recorder, "-:3 E5:2 D5:1 C5:3 B4:3 -:3 A4:2 D5:1 B4:3 E4:3", 48, 0.05, 0.4, 0.65, 0.9)
    for b in range(0, 96, 12):
        t.note(choir, "A3", b, 10, 0.028, -0.4, 0.7)
        t.note(choir, "E4", b + 1, 8, 0.022, 0.4, 0.7)
    for b in (0, 48):
        t.note(bell, "A3", b, 4, 0.07, 0.55, 0.85)
    return t, -23


def chapel():
    """Plainchant in parallel fifths, candles, one small bell"""
    t = Track("chapel", 56, 64, 5.5)
    chant = "D4:3 E4:1 F4:2 E4:1 D4:1 C4:2 D4:4 -:2"
    reply = "F4:2 G4:1 A4:3 G4:1 F4:1 E4:2 D4:4 -:2"
    for start, melody in ((0, chant), (16, reply), (32, chant), (48, reply)):
        t.line(choir, melody, start, 0.1, -0.15, 0.6)
    down = {"D4": "G3", "E4": "A3", "F4": "Bb3", "G4": "C4", "A4": "D4", "C4": "F3"}
    for start, melody in ((32, chant), (48, reply)):
        fifths = " ".join(down.get(w.split(":")[0], "-") + ":" + w.split(":")[1] for w in melody.split())
        t.line(choir, fifths, start, 0.07, 0.3, 0.6)
    for i, p in enumerate(["D3", "D3", "Bb2", "C3"] * 2):
        t.note(viol, p, i * 8, 8, 0.065, 0, 0.45)
    for i, c in enumerate(["D4 F4 A4", "C4 F4 A4", "Bb3 D4 F4", "C4 E4 G4"] * 2):
        t.arpeggio(harp, c, i * 8 + 2, 1, 5, 0.06, 0.35, 0.6)
    for b in (0, 32):
        t.note(bell, "D5", b, 4, 0.035, -0.5, 0.9)
    return t, -23


def skirmish():
    """Two desperate men and a drum"""
    t = Track("skirmish", 116, 128, 1.6)
    roots = ["D", "D", "Bb", "C", "D", "D", "G", "A"] * 4
    octave = {"D": 2, "Bb": 1, "C": 2, "G": 1, "A": 1}
    fifth = {"D": "A2", "Bb": "F2", "C": "G2", "G": "D2", "A": "E2"}
    for i, r in enumerate(roots):
        at = i * 4
        root = f"{r}{octave[r]}"
        up = f"{r}{octave[r] + 1}"
        for k, p in enumerate([root, root, up, root, fifth[r], root, up, fifth[r]]):
            t.note(viol, p, at + k * 0.5, 0.28, 0.2 if k % 4 == 0 else 0.14, -0.1, 0.18)
        for off, g, f in ((0, 0.42, 58.0), (1.5, 0.24, 58.0), (2, 0.34, 76.0), (3, 0.2, 58.0), (3.5, 0.24, 76.0)):
            t.note(drum, f, at + off, 1, g, 0.0, 0.2)
        for k in range(8):
            t.note(tick, 1.0, at + k * 0.5, 1, 0.07 if k % 2 else 0.04, 0.35, 0.15)
    for start in (0, 64):
        t.arpeggio(lute, "D4 F4 A4 F4 D4 E4 F4 E4", start, 0.5, 64, 0.1, 0.35, 0.2)
    theme = "D4:1 A4:2 G4:1 F4:1.5 E4:0.5 F4:1 D4:1 Bb3:2 D4:1 F4:1 E4:2 C4:2 "
    theme += "D4:1 A4:2 C5:1 A4:1.5 G4:0.5 F4:1 D4:1 G4:2 Bb4:1 G4:1 A4:3 -:1"
    for start in (32, 96):
        t.line(viol, theme, start, 0.17, 0.2, 0.35, 0.9)
    t.line(recorder, theme.replace("4:", "5:").replace("3:", "4:"), 96, 0.05, -0.4, 0.4, 0.85)
    return t, -20


def nightfall():
    """The bells ring backward and the dead come home"""
    t = Track("nightfall", 92, 128, 3.4)
    peal = ["A4", "G4", "F4", "Eb4", "D4"]        # every peal falls from high to low
    for start in (0, 32, 64, 96):
        for i, p in enumerate(peal):
            t.note(bell_backward, p, start + i * 2, 2, 0.085, 0.6 - i * 0.3, 0.6)
    for i, r in enumerate((["D2", "D2", "Eb2", "D2"] * 8)):
        at = i * 4
        for off, g, f in ((0, 0.5, 46.0), (0.75, 0.3, 46.0), (2.5, 0.34, 62.0)):
            t.note(drum, f, at + off, 1, g, 0, 0.35)
        t.note(viol, r, at, 4, 0.16, -0.1, 0.25)
        if i >= 8:
            for k in range(8):
                t.note(viol, r[:-1] + "3", at + k * 0.5, 0.22, 0.1 if k % 3 == 0 else 0.06, 0.2, 0.25)
            for k in (1, 3, 3.5):
                t.note(tick, 1.0, at + k, 1, 0.07, -0.4, 0.3)
    clusters = ["D3 A3 D4 Eb4", "D3 Bb3 D4 F4", "Eb3 Bb3 Eb4 G4", "D3 A3 C#4 D4"]
    for i in range(12):
        t.chord(choir, clusters[i % 4], 32 + i * 8, 7, 0.06, 0.7, 0.55)
    for start in (64, 96):
        t.line(viol, "D4:2 A4:3 G4:1 F4:2 Eb4:2 F4:1 D4:5 D4:2 A4:2 C5:2 Bb4:2 A4:2 F4:2 Eb4:2 D4:2", start, 0.13, 0.35, 0.4)
    return t, -20


def dawn():
    """The ember theme again, in the light"""
    t = Track("dawn", 66, 64, 3.6)
    bars = ["D3 A3 D4 F#4", "G2 D3 B3 D4", "D3 A3 D4 F#4", "A2 E3 C#4 E4",
            "B2 F#3 B3 D4", "G2 D3 B3 D4", "A2 E3 A3 C#4", "D3 A3 D4 F#4"] * 2
    for i, c in enumerate(bars):
        p = c.split()
        t.arpeggio(harp, " ".join([p[0], p[1], p[2], p[3], p[2], p[1], p[2], p[1]]), i * 4, 0.5, 8, 0.1, -0.3, 0.4)
        t.chord(viol, c, i * 4, 4, 0.038 if i < 8 else 0.05, 0.5, 0.45)
    major = ("D4:2 A4:2 G4:2 F#4:1 G4:1 F#4:2 D4:2 E4:4 "
             "D4:2 A4:2 B4:2 A4:1 G4:1 E4:2 C#4:2 D4:4")
    t.line(recorder, major, 0, 0.07, 0.3, 0.55, 0.95)
    t.line(viol, major, 32, 0.1, 0.25, 0.45)
    for i, p in enumerate(["D4", "D4", "D4", "E4", "F#4", "G4", "E4", "F#4"]):
        t.note(choir, p, 32 + i * 4, 4, 0.06, -0.3, 0.65)
    return t, -21


def river_road():
    """The same two walkers as the ditch road, in better weather, with company"""
    t = Track("river_road", 88, 96, 2.2)
    bars = ["F3 C4 F4 A4", "C3 G3 C4 E4", "D3 A3 D4 F4", "Bb2 F3 Bb3 D4",
            "F3 C4 F4 A4", "G2 D3 Bb3 D4", "C3 G3 C4 E4", "F3 C4 F4 A4"] * 3
    for i, c in enumerate(bars):
        p = c.split()
        t.arpeggio(harp, " ".join([p[0], p[1], p[2], p[3], p[2], p[3], p[1], p[2]]), i * 4, 0.5, 8, 0.095, -0.3, 0.35)
        t.note(lute, p[0], i * 4, 2, 0.15, -0.1, 0.25)
        t.note(lute, p[2], i * 4 + 2, 1, 0.1, -0.1, 0.25)
        t.note(drum, 80.0, i * 4, 1, 0.1, 0.05, 0.3)
        t.note(tick, 1.0, i * 4 + 2, 1, 0.035, 0.3, 0.2)
    tune = ("A4:2 G4:1 F4:1 G4:2 E4:2 F4:1.5 E4:0.5 D4:2 D4:2 F4:2 "
            "A4:2 C5:1 A4:1 Bb4:1 A4:1 G4:2 E4:1 F4:1 G4:2 F4:3 -:1")
    t.line(recorder, tune, 32, 0.08, 0.3, 0.45, 0.93)
    t.line(viol, tune, 64, 0.075, 0.3, 0.4)
    t.line(viol, "F3:4 C3:4 D3:4 Bb2:4 F3:4 G2:4 C3:4 F3:4", 64, 0.07, -0.2, 0.35)
    return t, -22


def staithe():
    """A market dance that can't find its way to the last note.
    The tune keeps arriving a step short of home, and the drone under it never changes."""
    t = Track("staithe", 104, 144, 2.2)
    bars = ["G2 D3 G3 B3", "G2 D3 G3 B3", "C3 G3 C4 E4", "D3 A3 D4 F#4"] * 12
    for i, c in enumerate(bars):
        p = c.split()
        at = i * 3
        t.note(lute, p[0], at, 1, 0.16, -0.25, 0.22)
        t.note(lute, p[2], at + 1, 1, 0.09, -0.2, 0.22)
        t.note(lute, p[3], at + 2, 1, 0.09, -0.15, 0.22)
        t.note(drum, 84.0, at, 1, 0.15, 0.1, 0.25)
        t.note(drum, 110.0, at + 2, 1, 0.07, 0.15, 0.25)
        if i % 2:
            t.note(tick, 1.0, at + 1.5, 1, 0.05, 0.35, 0.2)
    dance = ("D5:1 B4:1 G4:1 A4:2 B4:1 C5:1 B4:1 A4:1 F#4:3 "
             "D5:1 B4:1 G4:1 A4:2 B4:1 E5:1 D5:1 C5:1 A4:2 F#4:1 ")
    for start in (0, 24, 72, 96):
        t.line(recorder, dance, start, 0.075, 0.25, 0.35, 0.82)
    t.line(viol, dance.replace("5:", "x:").replace("4:", "3:").replace("x:", "4:"), 24, 0.085, 0.4, 0.3, 0.85)
    # The band drops to a murmur and the dance goes round again in the wrong light
    t.line(viol, "Eb4:3 D4:3 C4:3 A3:3 Eb4:3 D4:3 F#4:6", 48, 0.085, 0.3, 0.45)
    t.line(viol, "Eb4:3 D4:3 C4:3 A3:3 Bb3:3 D4:3 F#4:6", 120, 0.085, 0.3, 0.45)
    for start in (48, 120):
        t.chord(choir, "G3 D4", start, 22, 0.035, 0.6, 0.7)
    for b in range(0, 144, 12):
        t.note(viol, "G2", b, 12, 0.05, 0, 0.3)
    return t, -22


def tollhouse():
    """A lullaby that has been sung nineteen nights running"""
    t = Track("tollhouse", 58, 72, 4.2)
    bars = ["D3 A3 F4", "C3 G3 E4", "Bb2 F3 D4", "A2 E3 C#4",
            "D3 A3 F4", "G2 D3 Bb3", "A2 E3 C#4", "D3 A3 D4"] * 3
    for i, c in enumerate(bars):
        p = c.split()
        at = i * 3
        t.note(harp, p[0], at, 2, 0.11, -0.2, 0.5)
        t.note(harp, p[1], at + 1, 1, 0.075, -0.1, 0.5)
        t.note(harp, p[2], at + 2, 1, 0.075, 0.0, 0.5)
    lullaby = "A4:2 F4:1 G4:2 E4:1 F4:2 D4:1 E4:3 A4:2 F4:1 Bb4:2 G4:1 A4:1 G4:1 E4:1 D4:3"
    t.line(recorder, lullaby, 0, 0.06, 0.25, 0.6, 0.95)
    t.line(viol, lullaby, 24, 0.07, 0.3, 0.5)
    t.line(viol, "D3:6 Bb2:6 D3:6 A2:6", 24, 0.055, -0.2, 0.45)
    # Last time round the tune gives out, and only the rocking is left
    t.line(recorder, "A4:2 F4:1 G4:2 E4:1 F4:3 -:15", 48, 0.05, 0.25, 0.7, 0.95)
    t.note(choir, "D4", 57, 10, 0.035, -0.4, 0.75)
    t.note(choir, "A4", 58, 8, 0.025, 0.4, 0.75)
    return t, -24


def bridge():
    """Forty paces, and forty again: footsteps, and a light at the far end"""
    t = Track("bridge", 100, 128, 2.8)
    roots = ["D", "D", "F", "E", "D", "D", "Bb", "A"] * 4
    low = {"D": "D2", "F": "F2", "E": "E2", "Bb": "Bb1", "A": "A1"}
    up = {"D": "D3", "F": "F3", "E": "E3", "Bb": "Bb2", "A": "A2"}
    for i, r in enumerate(roots):
        at = i * 4
        for k in range(4):                       # walking, never faster, never slower
            t.note(drum, 54.0 if k % 2 == 0 else 64.0, at + k, 1, 0.4 if k == 0 else 0.26, 0.15 if k % 2 else -0.15, 0.3)
        t.note(viol, low[r], at, 4, 0.14, -0.1, 0.25)
        if i >= 4:
            for k in range(8):
                t.note(viol, up[r], at + k * 0.5, 0.24, 0.12 if k % 3 == 0 else 0.07, 0.15, 0.22)
        if i >= 8:
            for k in (0.5, 1.5, 2.75, 3.5):
                t.note(tick, 1.0, at + k, 1, 0.06, 0.4, 0.25)
    t.arpeggio(harp, "D5 A4 F5 A4 E5 A4", 32, 0.5, 64, 0.05, 0.5, 0.55)        # the lantern
    t.arpeggio(harp, "D5 A4 F5 A4 E5 A4", 96, 0.5, 64, 0.06, 0.5, 0.55)
    theme = "D4:2 A4:3 G4:1 F4:2 E4:1 F4:1 D4:4 -:2 D4:2 A4:2 C5:2 Bb4:1 A4:1 G4:2 A4:4 -:2"
    t.line(viol, theme, 32, 0.14, 0.3, 0.4)
    t.line(viol, theme, 96, 0.16, 0.3, 0.4)
    t.line(recorder, theme.replace("5:", "6:").replace("4:", "5:"), 96, 0.04, -0.4, 0.5, 0.9)
    for i, c in enumerate(["D3 A3 D4 F4", "F3 C4 F4 A4", "D3 A3 D4 E4", "Bb2 F3 Bb3 D4"] * 2):
        t.chord(choir, c, 64 + i * 8, 7, 0.055, 0.7, 0.55)
    for b in (64, 72, 80, 88):
        t.note(bell, "D4", b, 4, 0.05, -0.5, 0.8)
    return t, -20


TRACKS = {f.__name__: f for f in (embers, ditch_road, ashby, chapel, skirmish, nightfall, dawn,
                                  river_road, staithe, tollhouse, bridge)}

if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    (out / ".gdignore").touch()   # keep Godot from importing the WAVs
    for name in sys.argv[2:] or TRACKS:
        track, loudness = TRACKS[name]()
        audio = track.render(loudness)
        wavfile.write(out / f"{name}.wav", SR, np.round(audio * 32767).astype(np.int16))
        seam = np.abs(audio[0] - audio[-1]).max()
        print(f"{name:11} {len(audio) / SR:5.1f}s  peak {np.abs(audio).max():.2f}  loop seam {seam:.4f}")
