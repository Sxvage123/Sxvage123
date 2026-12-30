#!/usr/bin/env python3
"""Makes every sound of the game from nothing but math: no recordings, no samples, no other people's
music. Usage: python3 audio/make.py [name filter]
Writes audio/out/*.ogg, src/shared/Config/SoundLengths.luau and pictures of the waveforms."""
import json, subprocess, sys
from pathlib import Path
import numpy as np

RATE = 44100
HERE = Path(__file__).parent
OUT = HERE / "out"
rng = np.random.default_rng(7)

# --- Building blocks ---------------------------------------------------------------------------------


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def glide(points, seconds, shape="exp"):
    """A frequency that moves through points of (time 0-1, hertz)."""
    x = np.linspace(0, 1, int(seconds * RATE))
    times, values = zip(*points)
    if shape == "exp":
        return np.exp(np.interp(x, times, np.log(values)))
    return np.interp(x, times, values)


def tone(freq, seconds=None, harmonics=(1,), phase=0.0):
    freq = np.full(int(seconds * RATE), float(freq)) if np.isscalar(freq) else freq
    angle = 2 * np.pi * np.cumsum(freq) / RATE + phase
    out = np.zeros(len(freq))
    for number, level in enumerate(harmonics, 1):
        # Nothing above what the file can hold.
        out += np.where(freq * number < RATE * 0.45, np.sin(angle * number), 0) * level
    return out


def env(seconds, attack=0.005, decay=None, hold=0.0, release=0.01, curve=4.0):
    """Up quickly, stay, then fade away like something that was hit."""
    x = t(seconds)
    decay = decay or max(0.01, seconds - attack - hold)
    out = np.minimum(1, x / max(attack, 1e-4))
    fall = np.clip((x - attack - hold) / decay, 0, 1)
    out *= np.exp(-curve * fall) * (1 - fall ** 6)
    tail = int(release * RATE)
    if tail:
        out[-tail:] *= np.linspace(1, 0, tail)
    return out


def shape(points, seconds):
    x = np.linspace(0, 1, int(seconds * RATE))
    times, values = zip(*points)
    return np.interp(x, times, values)


def noise(seconds):
    return rng.standard_normal(int(seconds * RATE))


def band(signal, low, high, soft=0.35):
    """Keeps what lies between two pitches, with soft edges."""
    size = len(signal)
    spectrum = np.fft.rfft(signal, size * 2)
    freq = np.maximum(np.fft.rfftfreq(size * 2, 1 / RATE), 1)
    octaves = np.log2(freq)
    keep = 1 / (1 + np.exp(-(octaves - np.log2(low)) / soft * 2)) / (1 + np.exp((octaves - np.log2(high)) / soft * 2))
    return np.fft.irfft(spectrum * keep)[:size]


def room(signal, seconds=0.35, wet=0.18, tail=True):
    """A small, warm room."""
    size = int(seconds * RATE)
    echo = band(rng.standard_normal(size), 200, 4500) * np.exp(-np.linspace(0, 7, size))
    echo /= np.sqrt(np.sum(echo ** 2))
    total = len(signal) + (size if tail else 0)
    span = len(signal) + size
    out = np.fft.irfft(np.fft.rfft(signal, span) * np.fft.rfft(echo, span), span)[:total]
    dry = np.zeros(total)
    dry[: len(signal)] = signal
    return dry + out * wet


def mix(seconds, *layers):
    out = np.zeros(int(seconds * RATE))
    for start, level, signal in layers:
        at = int(start * RATE)
        part = signal[: max(0, len(out) - at)]
        out[at : at + len(part)] += part * level
    return out


def fm(freq, ratio, depth, seconds):
    x = t(seconds)
    return np.sin(2 * np.pi * freq * x + depth * np.exp(-x * 9) * np.sin(2 * np.pi * freq * ratio * x))


def note(name):
    steps = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    semitone = steps[name[0]] + name.count("#") - name.count("b")
    return 440 * 2 ** ((semitone - 9) / 12 + int(name[-1]) - 4)


def marimba(freq, seconds=0.7):
    return (tone(freq, seconds) * env(seconds, 0.002, curve=6) + 0.32 * tone(freq * 3.93, seconds) * env(seconds, 0.001, 0.12, curve=5)
            + 0.1 * tone(freq * 9.2, seconds) * env(seconds, 0.001, 0.04))


def pluck(freq, seconds=0.9, bright=0.5):
    """A string: a burst of noise that goes round and round (Karplus-Strong)."""
    size = max(2, int(RATE / freq))
    ring = band(np.tile(rng.uniform(-1, 1, size), 3), 60, 1500 + 7000 * bright)[size : 2 * size]
    count = int(seconds * RATE)
    out = np.empty(count)
    for start in range(0, count, size):
        chunk = ring[: count - start]
        out[start : start + len(chunk)] = chunk
        ring = 0.996 * (0.5 * ring + 0.5 * np.roll(ring, 1))
    # The ring is a whole number of samples long and smoothing delays it by half of one, so correct the pitch.
    x = np.arange(count) * (freq * (size + 0.5) / RATE)
    out = np.interp(x, np.arange(count), out, right=0)
    return out / max(1e-6, np.abs(out).max()) * env(seconds, 0.002, curve=3)


def voice(freq, vowel, seconds, breath=0.05):
    """A little creature: a buzzing throat and two mouth shapes."""
    throat = tone(freq, harmonics=[1 / n for n in range(1, 26)]) + noise(seconds)[: len(freq)] * breath
    first, second = vowel
    return band(throat, first * 0.75, first * 1.3, 0.25) * 1.0 + band(throat, second * 0.85, second * 1.18, 0.2) * 0.7


# --- Sounds ------------------------------------------------------------------------------------------------


def tap():
    return mix(0.09, (0, 1, tone(glide([(0, 620), (1, 380)], 0.09)) * env(0.09, 0.001, curve=6)),
               (0, 0.25, band(noise(0.02), 1500, 6000) * env(0.02, 0.0005)))


def grab():
    pop = tone(glide([(0, 260), (0.35, 760), (1, 980)], 0.13)) * env(0.13, 0.002, curve=5)
    return mix(0.2, (0, 1, pop), (0.045, 0.4, tone(1318, 0.12, (1, 0.2)) * env(0.12, 0.002, curve=7)))


def drop():
    return tone(glide([(0, 720), (1, 210)], 0.17)) * env(0.17, 0.003, curve=4)


def gulp():
    down = tone(glide([(0, 330), (0.45, 120), (0.7, 190), (1, 300)], 0.24), harmonics=(1, 0.5, 0.2))
    wet = band(noise(0.24), 250, 900) * shape([(0, 0), (0.15, 0.5), (0.5, 0.1), (1, 0)], 0.24)
    plop = tone(glide([(0, 180), (1, 620)], 0.07)) * env(0.07, 0.002, curve=4)
    return mix(0.32, (0, 1, down * shape([(0, 0), (0.05, 1), (0.5, 0.9), (0.75, 0.5), (1, 0)], 0.24)), (0, 0.5, wet), (0.21, 0.8, plop))


def happy():
    parts = []
    for index, (low, high) in enumerate([(520, 880), (640, 1120), (700, 1400)]):
        pitch = glide([(0, low), (0.6, high), (1, high * 0.93)], 0.16)
        parts.append((index * 0.15, 1, voice(pitch, (900, 2300), 0.16) * shape([(0, 0), (0.15, 1), (0.7, 0.8), (1, 0)], 0.16)))
    return room(mix(0.5, *parts), 0.2, 0.12)


def cry():
    wobble = 1 + 0.035 * np.sin(2 * np.pi * 7.5 * t(0.95))
    wail = voice(glide([(0, 420), (0.25, 610), (1, 360)], 0.95) * wobble, (750, 1500), 0.95)
    wail *= shape([(0, 0), (0.12, 1), (0.6, 0.7), (1, 0)], 0.95)
    sniff = band(noise(0.13), 1400, 5200) * shape([(0, 0), (0.6, 1), (1, 0)], 0.13)
    return room(mix(1.5, (0, 1, wail), (1.05, 0.28, sniff), (1.25, 0.36, sniff)), 0.2, 0.1)


def size_up():
    out = [(index * 0.085, 0.8, marimba(note(name), 0.8)) for index, name in enumerate(["C5", "E5", "G5", "C6"])]
    for name in ["E5", "G5", "C6", "E6"]:
        out.append((0.36, 0.42, tone(note(name), 0.9, (1, 0.3, 0.12)) * env(0.9, 0.01, curve=4)))
    rise = band(noise(0.36), 1200, 7000) * shape([(0, 0), (0.95, 0.35), (1, 0)], 0.36)
    return room(mix(1.35, *out, (0, 0.6, rise)), 0.4, 0.22)


def coins():
    out = []
    for index in range(6):
        ring = tone(2093 * 2 ** (index / 12 * 0.8), 0.18, (1, 0, 0.3)) * env(0.18, 0.001, curve=7)
        out.append((index * 0.055 + 0.008 * (index % 2), 0.7, ring))
        out.append((index * 0.055, 0.25, tone(3520, 0.05) * env(0.05, 0.001)))
    return mix(0.52, *out)


def buy():
    return room(mix(0.55, (0, 0.8, marimba(note("G5"), 0.4)), (0.07, 0.9, marimba(note("C6"), 0.48)),
                    (0.07, 0.35, tone(note("E6"), 0.4, (1, 0, 0.25)) * env(0.4, 0.001, curve=6))), 0.25, 0.15)


def no():
    def bump(freq):
        return tone(freq, 0.13, (1, 0.35, 0.18)) * env(0.13, 0.006, curve=3.5)
    return mix(0.3, (0, 1, bump(233)), (0.13, 1, bump(185)))


def snore():
    """One long breath in and one out. Loops."""
    seconds = 4.0
    x = t(seconds)
    flutter = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(glide([(0, 24), (0.45, 31), (1, 27)], seconds)) / RATE)
    rough = band(noise(seconds), 60, 420) * 1.4 + tone(glide([(0, 62), (0.4, 78), (1, 60)], seconds), harmonics=(1, 0.7, 0.4, 0.2)) * 0.5
    into = rough * flutter ** 2 * shape([(0, 0), (0.05, 0.3), (0.3, 1), (0.41, 0), (1, 0)], seconds)
    whistle = tone(glide([(0, 700), (0.55, 760), (0.95, 520), (1, 520)], seconds)) * shape([(0, 0), (0.55, 0), (0.62, 0.05), (0.85, 0.035), (0.95, 0), (1, 0)], seconds)
    out = band(noise(seconds), 180, 1100) * shape([(0, 0), (0.52, 0), (0.6, 0.5), (0.9, 0.12), (1, 0)], seconds)
    return into + out * 0.6 + whistle * (1 + 0.2 * np.sin(2 * np.pi * 5 * x))


def growl():
    """HUH?! He is awake."""
    pitch = glide([(0, 58), (0.2, 74), (0.6, 96), (1, 64)], 1.5) * (1 + 0.05 * np.sin(2 * np.pi * 26 * t(1.5)))
    throat = voice(pitch, (420, 950), 1.5, 0.35) + tone(pitch, harmonics=(1, 0.8, 0.5, 0.3)) * 0.35
    out = np.tanh(throat * 1.3) * shape([(0, 0), (0.08, 0.8), (0.55, 1), (1, 0)], 1.5)
    return room(out, 0.7, 0.35)


def sneeze():
    """Ah... ah... CHOO! Woken for Robux."""
    ah = lambda f, s: voice(glide([(0, f), (1, f * 1.25)], s), (800, 1250), s, 0.25) * shape([(0, 0), (0.3, 0.7), (1, 0)], s)
    choo = (band(noise(0.5), 500, 6500) * 0.9 + tone(glide([(0, 300), (1, 80)], 0.5), harmonics=(1, 0.6, 0.3)) * 0.5) * env(0.5, 0.004, curve=5)
    return room(mix(1.45, (0, 0.6, ah(150, 0.3)), (0.38, 0.8, ah(180, 0.36)), (0.86, 1.6, choo)), 0.6, 0.3)


def whoosh():
    seconds = 0.75
    out = np.zeros(int(seconds * RATE))
    x = np.linspace(0, 1, len(out))
    base = noise(seconds)
    # The wind gets higher as the hand comes down.
    for center, middle in [(260, 0.25), (520, 0.5), (1050, 0.75), (2000, 0.9)]:
        out += band(base, center * 0.6, center * 1.6) * np.exp(-((x - middle) / 0.22) ** 2)
    return out * shape([(0, 0), (0.85, 1), (1, 0)], seconds)


def slam():
    boom = tone(glide([(0, 130), (0.25, 52), (1, 34)], 0.7), harmonics=(1, 0.35, 0.1)) * env(0.7, 0.002, curve=4)
    slap = band(noise(0.16), 300, 5000) * env(0.16, 0.001, curve=6)
    rattle = sum(tone(f, 0.45) * env(0.45, 0.001, curve=6) * 0.07 for f in (1430, 2210, 3170))
    return room(np.tanh(mix(0.85, (0, 1.5, boom), (0, 0.9, slap), (0.03, 0.6, rattle)) * 1.2), 0.5, 0.25)


def caught():
    slide = tone(glide([(0, 740), (0.15, 700), (1, 170)], 0.8) * (1 + 0.025 * np.sin(2 * np.pi * 9 * t(0.8))), harmonics=(1, 0.25, 0.3, 0.1))
    return room(mix(1.05, (0, 0.8, slide * shape([(0, 0), (0.04, 1), (0.8, 0.6), (1, 0)], 0.8)), (0.8, 0.9, tone(glide([(0, 170), (1, 90)], 0.22), harmonics=(1, 0.5)) * env(0.22, 0.003))), 0.3, 0.15)


def phew():
    air = band(noise(0.55), 700, 3800) * shape([(0, 0), (0.12, 0.9), (0.4, 0.5), (1, 0)], 0.55)
    say = voice(glide([(0, 420), (0.2, 520), (1, 250)], 0.55), (620, 1300), 0.55, 0.3) * shape([(0, 0), (0.15, 0.7), (0.5, 0.5), (1, 0)], 0.55)
    return mix(0.6, (0, 0.5, air), (0.02, 1, say))


def alert():
    beep = lambda f: tone(f, 0.1, (1, 0, 0.33, 0, 0.12)) * env(0.1, 0.003, hold=0.05, curve=3)
    return mix(0.26, (0, 1, beep(880)), (0.12, 1, beep(1175)))


def pot():
    ring = sum(tone(f, 0.9) * env(0.9, 0.001, curve=c) * level for f, c, level in ((612, 6, 1), (1433, 7, 0.7), (2290, 8, 0.5), (3541, 10, 0.35), (4710, 12, 0.2)))
    return mix(1.0, (0, 1, ring), (0, 0.5, band(noise(0.04), 800, 7000) * env(0.04, 0.0005)), (0.17, 0.35, ring), (0.29, 0.16, ring), (0.37, 0.08, ring))


def break_out():
    crack = np.tanh(band(noise(0.5), 200, 6000) * env(0.5, 0.001, curve=5) * 2)
    boom = tone(glide([(0, 150), (0.2, 60), (1, 36)], 0.9), harmonics=(1, 0.4)) * env(0.9, 0.002, curve=3.5)
    splinters = [(0.1 + 0.055 * i, 0.35 * 0.86 ** i, marimba(300 + 90 * ((i * 5) % 7), 0.2)) for i in range(10)]
    chord = [(0.55 + 0.07 * i, 0.5, tone(note(n), 1.5, (1, 0.4, 0.22, 0.1)) * env(1.5, 0.01, curve=3.4)) for i, n in enumerate(["C4", "G4", "C5", "E5", "G5", "C6"])]
    return room(mix(2.3, (0, 1.1, crack), (0, 1.5, boom), *splinters, *chord), 0.6, 0.25)


# --- Music -------------------------------------------------------------------------------------------------


def song(beats, tempo, events):
    """Every tail wraps around to the start, so the loop has no seam."""
    size = int(round(beats * 60 / tempo * RATE))
    out = np.zeros(size)
    for beat, level, signal in events:
        at = int(round(beat * 60 / tempo * RATE))
        np.add.at(out, (at + np.arange(len(signal))) % size, signal * level)
    return out


def shaker(level=1.0):
    return band(noise(0.07), 5000, 12000) * env(0.07, 0.008, curve=5) * level


def kick():
    return tone(glide([(0, 120), (0.4, 55), (1, 45)], 0.22)) * env(0.22, 0.002, curve=5)


def music_yard():
    """Sunny and simple. C, A minor, F, G, with a tune that skips around."""
    events, tempo = [], 104
    chords = [["C4", "E4", "G4"], ["A3", "C4", "E4"], ["F3", "A3", "C4"], ["G3", "B3", "D4"]] * 2
    bass = ["C3", "A2", "F2", "G2"] * 2
    for bar, (chord, low) in enumerate(zip(chords, bass)):
        at = bar * 4
        for beat in (0, 2.5):
            events.append((at + beat, 0.55, pluck(note(low), 0.8, 0.15)))
        for beat in (1, 1.5, 3, 3.5):
            for index, name in enumerate(chord):
                events.append((at + beat + index * 0.025, 0.2 if beat % 1 else 0.28, pluck(note(name) * 1, 0.5, 0.5)))
        for beat in np.arange(0.5, 4, 1):
            events.append((at + beat, 0.1, shaker()))
    tune = [(0, "E5"), (0.5, "G5"), (1.5, "E5"), (2, "D5"), (3, "C5"), (4, "E5"), (5, "C5"), (5.5, "D5"), (6, "E5"), (8, "F5"), (8.5, "A5"), (9.5, "F5"),
            (10, "E5"), (11, "C5"), (12, "D5"), (12.5, "E5"), (13, "D5"), (14, "G4"), (16, "E5"), (16.5, "G5"), (17.5, "A5"), (18, "G5"), (19, "E5"),
            (20, "C5"), (20.5, "D5"), (21, "E5"), (22, "A5"), (24, "A5"), (24.5, "G5"), (25.5, "F5"), (26, "E5"), (27, "D5"), (28, "D5"), (28.5, "E5"), (29, "D5"), (30, "C5")]
    for beat, name in tune:
        events.append((beat, 0.5, marimba(note(name), 0.6)))
    return song(32, tempo, events)


def music_house():
    """Tiptoes. Low plucks that creep, a tune with holes in it, a clock."""
    events, tempo = [], 96
    walk = [["A2", "C3", "E3", "C3"], ["A2", "C3", "D#3", "C3"], ["D3", "F3", "A3", "F3"], ["E3", "D3", "B2", "G#2"]] * 2
    for bar, notes in enumerate(walk):
        for beat, name in enumerate(notes):
            events.append((bar * 4 + beat, 0.6, pluck(note(name), 0.32, 0.12)))
        for beat in range(4):
            events.append((bar * 4 + beat + 0.5, 0.05, shaker()))
            events.append((bar * 4 + beat, 0.09, tone(2400 if beat % 2 else 1900, 0.03) * env(0.03, 0.001)))
    tune = [(0.5, "A4"), (1, "C5"), (1.5, "B4"), (2.5, "E5"), (5.5, "D#5"), (6, "C5"), (6.5, "A4"), (8.5, "F5"), (9, "E5"), (9.5, "D5"), (10.5, "A4"), (12.5, "G#4"), (13, "B4"), (14, "E4"),
            (16.5, "A4"), (17, "C5"), (17.5, "B4"), (18.5, "A5"), (21, "G5"), (21.5, "F#5"), (22, "D#5"), (24.5, "D5"), (25, "F5"), (25.5, "A5"), (27, "F5"), (28, "E5"), (28.5, "D5"), (29, "B4"), (30, "A4")]
    for beat, name in tune:
        body = pluck(note(name), 0.35, 0.3) * 0.6
        body += tone(note(name), 0.35, (1, 0, 0.35, 0, 0.12)) * env(0.35, 0.012, curve=5) * 0.4
        events.append((beat, 0.42, body))
    return song(32, tempo, events)


def music_danger():
    """Run. A drum that will not stop, and strings that cannot agree."""
    events, tempo = [], 148
    roots = ["A2", "A2", "A#2", "A2", "A2", "A2", "C3", "B2"]
    for bar, root in enumerate(roots):
        for half in range(8):
            low = note(root) * (1 if half % 4 != 3 else 2 ** (6 / 12))
            saw = tone(low, 0.17, [1 / n for n in range(1, 16)]) * env(0.17, 0.006, curve=3)
            events.append((bar * 4 + half * 0.5, 0.34 if half % 2 else 0.46, band(saw, 60, 1600)))
        for beat in (0, 1, 2, 2.5, 3):
            events.append((bar * 4 + beat, 0.9, kick()))
        for beat in (1, 3):
            events.append((bar * 4 + beat, 0.22, band(noise(0.14), 900, 5000) * env(0.14, 0.001, curve=6)))
        for index, name in enumerate(["E5", "F5", "E5", "D#5"]):
            if bar % 2:
                events.append((bar * 4 + index, 0.2, tone(note(name) * (1 + 0.004 * np.sin(2 * np.pi * 6 * t(0.32))), None, (1, 0.6, 0.4, 0.25)) * env(0.32, 0.02, curve=2.5)))
    return song(32, tempo, events)


SOUNDS = {
    "Tap": tap, "Grab": grab, "Drop": drop, "Gulp": gulp, "Happy": happy, "Cry": cry, "SizeUp": size_up, "Coins": coins,
    "Buy": buy, "No": no, "Snore": snore, "Growl": growl, "Sneeze": sneeze, "Whoosh": whoosh, "Slam": slam, "Alert": alert,
    "Caught": caught, "Phew": phew, "Pot": pot, "BreakOut": break_out,
    "MusicYard": music_yard, "MusicHouse": music_house, "MusicDanger": music_danger,
}
LOOPS = {"Snore", "MusicYard", "MusicHouse", "MusicDanger"}

# --- Finishing ---------------------------------------------------------------------------------------------
TARGET_DB, PEAK_DB = -15.0, -1.0


def loudness(signal, window=0.1):
    """How loud the loudest tenth of a second is, the way ears hear it: bass counts less."""
    heard = band(signal, 150, 9000, 0.8)
    size = min(len(heard), int(window * RATE))
    power = np.convolve(heard ** 2, np.ones(size) / size, "valid") if len(heard) < RATE * 3 else \
        np.array([np.mean(heard[i : i + size] ** 2) for i in range(0, len(heard) - size, size // 4)])
    return 10 * np.log10(max(power.max(), 1e-12))


def finish(name, signal):
    signal = signal - np.mean(signal)
    if name not in LOOPS:
        fade = min(len(signal) // 4, int(0.012 * RATE))
        signal[-fade:] *= np.linspace(1, 0, fade)
    for _ in range(4):
        signal = signal * 10 ** ((TARGET_DB - loudness(signal)) / 20)
        # Round off peaks instead of cutting them.
        limit = 10 ** (PEAK_DB / 20)
        over = np.abs(signal) > limit * 0.7
        signal = np.where(over, np.sign(signal) * limit * (0.7 + 0.3 * np.tanh((np.abs(signal) / limit - 0.7) / 0.3)), signal)
    return signal


def picture(done):
    """All waveforms and spectrograms on one sheet, to find silence, clipping and clicks by eye."""
    from PIL import Image, ImageDraw
    wide, high, columns = 330, 150, 4
    rows = -(-len(done) // columns)
    sheet = Image.new("RGB", (wide * columns, high * rows), (24, 20, 36))
    draw = ImageDraw.Draw(sheet)
    for index, (name, signal) in enumerate(done.items()):
        x0, y0 = index % columns * wide, index // columns * high
        size = 512
        hop = max(1, (len(signal) - size) // (wide - 12))
        frames = np.array([signal[i * hop : i * hop + size] * np.hanning(size) for i in range(wide - 12) if i * hop + size <= len(signal)] or [np.zeros(size)])
        power = 20 * np.log10(np.abs(np.fft.rfft(frames)) + 1e-4)
        lines = np.unique(np.geomspace(1, 200, 60).astype(int))
        image = np.clip((power[:, lines].T[::-1] + 50) / 80, 0, 1)
        color = np.stack([image * 255, image ** 2 * 200, 90 + image * 60], -1).astype(np.uint8)
        sheet.paste(Image.fromarray(color).resize((wide - 12, 60)), (x0 + 6, y0 + 84))
        middle = y0 + 50
        for x in range(wide - 12):
            piece = signal[len(signal) * x // (wide - 12) : len(signal) * (x + 1) // (wide - 12) + 1]
            draw.line([(x0 + 6 + x, middle - piece.max() * 30), (x0 + 6 + x, middle - piece.min() * 30)], fill=(120, 220, 140))
        draw.text((x0 + 8, y0 + 4), f"{name}  {len(signal) / RATE:.2f} s", fill=(255, 255, 255))
    sheet.save(HERE / "out" / "waveforms.png")


def main():
    OUT.mkdir(exist_ok=True)
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    done, problems = {}, []
    for name, make in SOUNDS.items():
        if only not in name:
            continue
        signal = finish(name, make())
        done[name] = signal
        seconds, peak, loud = len(signal) / RATE, np.abs(signal).max(), loudness(signal)
        quiet = np.argmax(np.abs(signal) > 0.02) / RATE
        ends = max(abs(signal[0]), abs(signal[-1])) if name not in LOOPS else abs(signal[0] - signal[-1])
        step = np.abs(np.diff(np.concatenate([signal, signal[:1]]) if name in LOOPS else signal)).max()
        print(f"{name:12} {seconds:6.2f} s  peak {20 * np.log10(peak):6.1f} dB  loud {loud:6.1f} dB  starts after {quiet * 1000:4.0f} ms  biggest step {step:.2f}")
        if peak > 0.95: problems.append(f"{name} clips")
        if abs(loud - TARGET_DB) > 1.5: problems.append(f"{name} is {loud:.1f} dB loud")
        if ends > 0.03: problems.append(f"{name} clicks at its ends ({ends:.3f})")
        if name not in LOOPS and name not in ("Growl", "Whoosh", "Sneeze", "Cry") and quiet > 0.012: problems.append(f"{name} starts late")
        if not np.isfinite(signal).all(): problems.append(f"{name} is broken")
        data = (signal * 32767).astype("<i2").tobytes()
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "5" if name in LOOPS else "6", str(OUT / f"{name}.ogg")], input=data, check=True)
        # What a player's phone will really decode.
        back = np.frombuffer(subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(OUT / f"{name}.ogg"), "-f", "s16le", "-ac", "1", "-"], capture_output=True, check=True).stdout, "<i2") / 32768
        # Packing may trim a few thousandths of a second of silence at the end, but never from a loop.
        if abs(len(back) - len(signal)) > (0 if name in LOOPS else 200): problems.append(f"{name}: {len(back)} samples came back instead of {len(signal)}")
        first = min(2000, len(back))
        if np.corrcoef(back[:first], signal[:first])[0, 1] < 0.95: problems.append(f"{name} starts differently after packing")
        if np.abs(back).max() > 0.999: problems.append(f"{name} clips after packing")
    picture(done)
    if not only:
        lines = "".join(f"\t{name} = {len(signal) / RATE:.2f},\n" for name, signal in done.items())
        (HERE.parent / "src/shared/Config/SoundLengths.luau").write_text(f"--!strict\n-- How long each sound is, in seconds. Written by audio/make.py.\nreturn {{\n{lines}}}\n")
    size = sum(path.stat().st_size for path in OUT.glob("*.ogg"))
    print(f"{len(done)} sounds, {size / 1024:.0f} KB")
    if problems:
        sys.exit("\n".join(problems))


main()
