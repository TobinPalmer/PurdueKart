"""Render Campus Circuit's original score and effects with NumPy, SciPy and FFmpeg.

Run with python3 after installing NumPy and SciPy and putting FFmpeg on PATH. The game uses the
rendered assets directly and has no Python dependency.
"""
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parent
RATE = 44100
BEAT = 19600  # 135 BPM
TAU = 2 * np.pi
RNG = np.random.default_rng(20261118)


def time(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def fade(t, attack, release):
    return np.minimum(t / attack, 1) * np.minimum((t[-1] - t) / release, 1)


def band(noise, low, high):
    return signal.sosfilt(signal.butter(2, [low, high], "bandpass", fs=RATE, output="sos"), noise)


def spectral_noise(seconds, low, high, periodic=False):
    t = time(seconds)
    noise = RNG.standard_normal(t.size)
    if not periodic:
        return band(noise, low, high)
    frequencies = np.fft.rfftfreq(t.size, 1 / RATE)
    weights = (1 - np.exp(-(frequencies / low) ** 2)) * np.exp(-(frequencies / high) ** 2)
    return np.fft.irfft(np.fft.rfft(noise) * weights, n=t.size)


def stereo(sample, pan=0.0):
    return sample[:, None] * np.array([np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)])


def add(track, sample, start, pan=0.0, gain=1.0):
    start %= track.shape[0]
    if sample.ndim == 1:
        sample = stereo(sample, pan)
    first = min(sample.shape[0], track.shape[0] - start)
    track[start:start + first] += sample[:first] * gain
    if first < sample.shape[0]:
        track[:sample.shape[0] - first] += sample[first:] * gain


def room(track, amount):
    left = track[:, 0].copy()
    right = track[:, 1].copy()
    for delay, volume in [(0.029, 0.51), (0.067, -0.32), (0.119, 0.21), (0.217, 0.15)]:
        offset = round(delay * RATE)
        track[:, 0] += np.roll(right, offset) * amount * volume
        track[:, 1] += np.roll(left, offset + 231) * amount * volume


def keyboard(note, duration, bite=0.75):
    t = time(duration)
    p = TAU * hz(note) * t
    tine = np.sin(p + 0.8 * bite * np.exp(-8 * t) * np.sin(p * 2.0))
    tine += 0.22 * np.sin(p * 2.002) * np.exp(-5.4 * t)
    tine += 0.14 * np.sin(p * 6.98 + 0.4) * np.exp(-24 * t)
    return tine * (0.72 * np.exp(-3.6 * t) + 0.28 * np.exp(-1.25 * t)) * fade(t, 0.007, 0.16)


def bass(note, duration):
    t = time(duration)
    p = TAU * hz(note) * t
    sound = np.sin(p) + 0.29 * np.sin(p * 2)
    sound += 0.2 * np.sin(p * 3 + 0.5) * np.exp(-7 * t)
    sound += 0.07 * np.sin(p * 5 + 1.4) * np.exp(-17 * t)
    return np.tanh(sound * 1.12) * (0.62 + 0.38 * np.exp(-8 * t)) * fade(t, 0.006, 0.053)


def reed(note, duration):
    t = time(duration)
    p = TAU * hz(note) * t - 0.54 * (1 - np.exp(-32 * t))
    p += 0.27 * np.sin(t * TAU * 5.5) * np.minimum(t * 4, 1)
    sound = np.sin(p) + 0.20 * np.sin(p * 2 + 0.4) + 0.17 * np.sin(p * 3)
    sound += 0.045 * np.sin(p * 5 + 1) + 0.068 * np.sin(p * 7) * np.exp(-14 * t)
    breath = 0.13 * spectral_noise(duration, 2200, 6600) * np.exp(-13 * t)
    return (sound + breath) * (0.76 + 0.24 * np.exp(-5 * t)) * fade(t, 0.035, 0.095)


def pluck(note, duration):
    t = time(duration)
    p = TAU * hz(note) * t
    harmonics = sum(np.sin(p * n + 0.31 * n) * np.exp(-t * (2.6 + n * 1.5)) / n for n in range(1, 9))
    pick = spectral_noise(duration, 900, 3800) * 0.15 * np.exp(-48 * t)
    return (harmonics + pick) * fade(t, 0.004, 0.055)


def drum(kind, variation=0):
    duration = {"kick": 0.36, "snare": 0.34, "hat": 0.115, "open": 0.25, "tom": 0.32, "ride": 0.46}[kind]
    t = time(duration)
    if kind == "kick":
        body = np.sin(TAU * (51 * t + 1.46 * (1 - np.exp(-40 * t)))) * np.exp(-13.4 * t)
        beater = spectral_noise(duration, 880, 4500) * np.exp(-145 * t)
        return (body + beater * 0.19) * fade(t, 0.0018, 0.025)
    if kind == "snare":
        noise = spectral_noise(duration, 860, 7900) * np.exp(-17 * t)
        body = np.sin(TAU * (177 * t + 0.76 * (1 - np.exp(-44 * t)))) * np.exp(-25 * t)
        wires = spectral_noise(duration, 2700, 9300) * np.exp(-34 * np.maximum(t - 0.011, 0))
        return (noise * 0.51 + body * 0.36 + wires * 0.28) * fade(t, 0.003, 0.03)
    if kind == "tom":
        p = TAU * ((123 + variation * 23) * t + 0.37 * (1 - np.exp(-30 * t)))
        sound = (np.sin(p) + 0.14 * np.sin(p * 1.44 + 0.3)) * np.exp(-15 * t)
        return sound * fade(t, 0.004, 0.03)
    decay = {"hat": 45, "open": 17, "ride": 10}[kind]
    metal = spectral_noise(duration, 5200, 14900)
    metal += 0.19 * sum(np.sin(TAU * f * t + variation) for f in (3077, 4292, 5419, 7451))
    return metal * np.exp(-decay * t) * fade(t, 0.0018, 0.028)


HARMONY = [
    (40, [55, 59, 62, 66, 71]),  # Em9
    (36, [55, 59, 64, 67, 71]),  # Cmaj7
    (45, [55, 59, 60, 64, 69]),  # Am9
    (47, [57, 62, 66, 69, 74]),  # B7#9
    (40, [55, 59, 62, 64, 66]),  # Em9
    (38, [55, 57, 59, 66, 69]),  # Gmaj9/D
    (36, [55, 59, 62, 64, 67]),  # Cmaj9
    (47, [57, 63, 66, 69, 75]),  # B7
    (36, [55, 59, 62, 64, 67]),  # Cmaj9
    (38, [54, 57, 60, 64, 69]),  # D9
    (43, [54, 57, 59, 62, 66]),  # Gmaj9
    (42, [54, 57, 60, 64, 67]),  # D9/F#
]
THEME = [
    [(0.5, 76, 0.49), (1.25, 79, 0.35), (1.75, 81, 0.35), (2.25, 83, 0.75), (3.5, 78, 0.42)],
    [(0, 79, 0.73), (1.5, 76, 0.38), (2, 74, 0.39), (2.75, 71, 0.99)],
    [(0.5, 72, 0.38), (1, 76, 0.62), (2, 79, 0.38), (2.75, 81, 0.42), (3.5, 84, 0.4)],
    [(0, 83, 0.64), (1, 81, 0.42), (1.5, 78, 0.45), (2.5, 75, 0.96)],
    [(0.5, 76, 0.45), (1.25, 79, 0.36), (1.75, 81, 0.34), (2.25, 83, 0.8), (3.5, 86, 0.4)],
    [(0, 88, 0.75), (1.5, 86, 0.4), (2, 83, 0.4), (2.75, 81, 0.89)],
    [(0.5, 79, 0.35), (1.25, 76, 0.43), (2, 74, 0.37), (2.5, 76, 0.38), (3, 79, 0.72)],
    [(0, 78, 0.5), (1, 75, 0.37), (1.5, 71, 0.45), (2.75, 75, 0.85)],
]
BRIDGE = [
    [(0, 72, 1.3), (1.5, 76, 0.48), (2.5, 79, 1.1)],
    [(0.25, 78, 0.75), (1.25, 76, 0.39), (2, 72, 0.55), (3.25, 74, 0.55)],
    [(0, 71, 1.0), (1.5, 74, 0.45), (2.5, 78, 0.47), (3.25, 81, 0.65)],
    [(0, 79, 0.75), (1.25, 78, 0.45), (2, 76, 0.55), (3.25, 74, 0.65)],
    [(0, 76, 1.0), (1.5, 79, 0.52), (2.5, 83, 1.17)],
    [(0, 81, 0.75), (1, 83, 0.45), (1.75, 86, 0.44), (2.5, 88, 1.09)],
    [(0.5, 84, 0.52), (1.25, 83, 0.46), (2, 79, 0.59), (3, 76, 0.84)],
    [(0, 78, 0.54), (1, 81, 0.49), (1.75, 83, 0.42), (2.5, 87, 1.13)],
]


def render_score():
    shape = (BEAT * 4 * 32, 2)
    core = np.zeros(shape, dtype=np.float32)
    drive = np.zeros_like(core)
    rush = np.zeros_like(core)
    arrangement = list(range(8)) * 2 + [8, 9, 10, 11, 0, 5, 2, 7] + list(range(8))
    kits = {name: [drum(name, variant) for variant in range(4)] for name in ("kick", "snare", "hat", "open", "tom", "ride")}
    for bar, harmony in enumerate(arrangement):
        root, chord = HARMONY[harmony]
        section, phrase = divmod(bar, 8)
        bridge = section == 2

        def put(track, sound, offset, pan=0.0, gain=1.0):
            add(track, sound, int((bar * 4 + offset) * BEAT), pan, gain)

        stabs = [(0, 1.2, 0.95), (1.45, 0.54, 0.73), (2.48, 0.79, 0.92), (3.47, 0.5, 0.48)]
        if bridge:
            stabs = [(0, 2.04, 0.93), (2.48, 1.56, 0.8)]
        for beat, length, velocity in stabs:
            for i, note in enumerate(chord):
                pan = [-0.65, 0.51, -0.33, 0.67, -0.14][i]
                put(core, keyboard(note, length, velocity), beat + i * 0.011, pan, 0.063 * velocity)
        traces = [(0, root, 0.71), (0.77, root + 12, 0.3), (1.51, root + 7, 0.38),
                  (2, root, 0.72), (2.76, root + 12, 0.32), (3.5, root + 10, 0.47)]
        if bridge:
            traces = [(0, root, 1.16), (1.49, root + 7, 0.48), (2.5, root + 12, 0.58), (3.47, root, 0.5)]
        for rhythm, note, length in traces:
            put(core, bass(note, length * 60 / 135), rhythm, 0, 0.20)
        motif = BRIDGE[phrase] if bridge else THEME[phrase]
        for i, (beat, note, length) in enumerate(motif):
            duration = length * 60 / 135 + 0.045
            if section == 1 and phrase in (2, 6) and i == len(motif) - 1:
                note += 2
            put(core, reed(note, duration), beat, -0.08, 0.095 if bridge else 0.107)
            put(core, reed(note, duration), beat + 0.75, 0.58, 0.019)
            if section in (1, 3) and (i + phrase) % 3 == 0:
                put(drive, pluck(note - 12, duration), beat + 0.026, 0.51, 0.061)
            if i % 2 == 0:
                put(rush, reed(note - 12, duration), beat + 0.011, 0.35, 0.055)
        for i, beat in enumerate([0.25, 0.74, 1.5, 1.76, 2.25, 2.74, 3.25, 3.76]):
            note = chord[(i + phrase) % len(chord)] + (12 if i % 3 != 0 else 0)
            put(rush, pluck(note, 0.24), beat, 0.52 if i % 2 else -0.42, 0.07 if i % 3 == 0 else 0.045)

        kick_steps = [0, 2] if bridge and phrase < 6 else [0, 0.76, 2, 2.75]
        if phrase in (3, 7):
            kick_steps = [0, 1.51, 2, 3.48]
        for i, beat in enumerate(kick_steps):
            put(core, kits["kick"][i % 4], beat, 0, 0.17 if i % 2 == 0 else 0.105)
            put(drive, kits["kick"][i % 4], beat, 0, 0.09 if i % 2 == 0 else 0.048)
        for beat in (1.017, 3.018):
            put(core, kits["snare"][bar % 4], beat, -0.085, 0.09 if bridge else 0.133)
            put(drive, kits["snare"][(bar + 1) % 4], beat, 0.16, 0.097)
        put(drive, kits["snare"][(bar + 2) % 4], 2.48, -0.17, 0.031)
        for i in range(8):
            beat = i / 2 + (0.042 if i % 2 else 0)
            kind = "open" if i == 5 or (i == 7 and phrase == 7) else "hat"
            put(core, kits[kind][i % 4], beat, 0.52, 0.034 if i % 2 else 0.048)
            if i % 2 == 1:
                put(drive, kits[kind][(i + bar) % 4], beat, -0.43, 0.05)
            if section != 2 or phrase >= 6:
                put(rush, kits["ride"][i % 4], beat, 0.75, 0.014 if i % 2 == 0 else 0.03)
        if phrase in (3, 7):
            for i, beat in enumerate([3.25, 3.5, 3.75]):
                put(drive, kits["tom"][2 - i], beat, (i - 1) * 0.42, 0.092)
                put(rush, kits["snare"][i], beat, (i - 1) * -0.36, 0.069)
        if section > 0 and phrase == 0:
            put(drive, kits["ride"][3], 0, -0.73, 0.10)
            put(rush, kits["tom"][0], 0, 0, 0.13)

    room(core, 0.25)
    room(drive, 0.22)
    room(rush, 0.33)
    for name, track in [("score", core), ("drive", drive), ("rush", rush)]:
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2",
             "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", "5", str(ROOT / (name + ".ogg"))],
            input=track.astype("<f4", copy=False).tobytes(),
            check=True,
        )


def write_wav(name, samples, ceiling=0.76, loop=False):
    level = max(0.01, np.max(np.abs(samples)))
    # One-shots fade in and out even after their last delay reflection.
    if not loop:
        envelope = fade(time(samples.shape[0] / RATE), 0.003, 0.022)
        samples = samples * (envelope[:, None] if samples.ndim == 2 else envelope)
    wavfile.write(ROOT / (name + ".wav"), RATE, np.rint(samples * (ceiling * 32767 / level)).astype("<i2"))


def render_vehicles():
    t = time(2.0)
    p = TAU * 48 * t + 0.066 * np.sin(TAU * 7.5 * t) + 0.039 * np.sin(TAU * 13.5 * t)
    flutter = 0.87 + 0.08 * np.sin(TAU * 6.5 * t) + 0.05 * np.sin(TAU * 14 * t + 0.3)
    lower = (np.sin(p) + 0.47 * np.sin(p * 2 + 0.6) + 0.27 * np.sin(p * 3 + 2.1))
    lower += 0.16 * np.sin(p * 5 + 0.8) + 0.11 * np.sin(p * 7 + 0.1)
    lower += 0.13 * spectral_noise(2, 130, 1000, periodic=True)
    upper = sum(np.sin(p * n + n * 0.27 + np.sin(p) * 0.19) * (0.74 / n ** 0.73) for n in range(2, 19))
    upper += 0.44 * spectral_noise(2, 300, 2700, periodic=True)
    upper *= 0.82 + 0.17 * np.cos(p * 2.0 + 0.6)
    write_wav("engine_low", np.tanh(lower * flutter * 0.7), 0.68, loop=True)
    write_wav("engine_load", np.tanh(upper * flutter * 0.85), 0.59, loop=True)

    road = spectral_noise(2, 220, 1800, True) * 0.45 + spectral_noise(2, 950, 4400, True) * 0.17
    road *= 0.7 + 0.15 * np.sin(TAU * 3.5 * t) + 0.08 * np.sin(TAU * 7.5 * t + 0.6)
    write_wav("road", road, 0.40, loop=True)
    grit = spectral_noise(2, 130, 1400, True) * 0.64 + spectral_noise(2, 900, 6000, True) * 0.37
    grit *= 0.64 + 0.23 * np.sin(TAU * 23.5 * t) + 0.09 * np.sin(TAU * 7.5 * t)
    write_wav("gravel", grit, 0.60, loop=True)
    tire_phase = TAU * 585 * t + 1.26 * np.sin(TAU * 4.5 * t) + 0.64 * np.sin(TAU * 12 * t)
    tire = 0.3 * np.sin(tire_phase) + 0.12 * np.sin(tire_phase * 2.00256)
    tire += spectral_noise(2, 510, 4600, periodic=True) * 0.69
    tire *= 0.68 + 0.14 * np.sin(TAU * 5 * t) + 0.14 * np.sin(TAU * 13.5 * t)
    write_wav("tire", tire, 0.57, loop=True)
    rush = spectral_noise(2, 235, 5200, periodic=True) + 0.55 * spectral_noise(2, 1190, 7900, periodic=True)
    rush *= 0.86 + 0.13 * np.sin(TAU * 16 * t)
    write_wav("jet", rush, 0.61, loop=True)


def bell(note, duration, bright):
    t = time(duration)
    p = TAU * hz(note) * t
    sample = (np.sin(p) + 0.35 * np.sin(p * 2.006 + 0.2) * np.exp(-10 * t))
    sample += bright * (0.28 * np.sin(p * 3.003) * np.exp(-14 * t) + 0.2 * np.sin(p * 6.89 + 1) * np.exp(-31 * t))
    return sample * np.exp(-t * 3.8 / max(0.35, duration)) * fade(t, 0.007, 0.041)


def chord_cue(name, notes, duration, ceiling=0.67, bright=0.85, drum_amount=0.0):
    mix = np.zeros((round(duration * RATE), 2))
    for i, (note, offset, length, gain) in enumerate(notes):
        tone = bell(note, length, bright)
        add(mix, tone, round(offset * RATE), 0.36 * np.sin(i * 2), gain)
        if offset + length + 0.062 < duration:
            add(mix, tone, round((offset + 0.061) * RATE), -0.58 * np.sin(i * 2), gain * 0.16)
    if drum_amount > 0:
        add(mix, drum("kick"), 0, gain=drum_amount)
    write_wav(name, mix, ceiling)


def render_cues():
    chord_cue("countdown", [(57, 0, 0.21, 0.48), (69, 0.012, 0.18, 0.43), (76, 0.019, 0.15, 0.18)], 0.30, drum_amount=0.25)
    chord_cue("go", [(52, 0, 0.43, 0.66), (64, 0, 0.36, 0.61), (71, 0.042, 0.33, 0.67),
                     (76, 0.094, 0.42, 0.76), (80, 0.14, 0.39, 0.48)], 0.70, drum_amount=0.40)
    chord_cue("pickup", [(72, 0, 0.21, 0.78), (79, 0.051, 0.24, 0.74), (84, 0.098, 0.29, 0.48)], 0.48, ceiling=0.60)
    chord_cue("grip", [(57, 0, 0.23, 0.62), (64, 0.032, 0.26, 0.61),
                       (69, 0.076, 0.31, 0.58), (73, 0.14, 0.34, 0.45)], 0.55)
    chord_cue("lap", [(62, 0, 0.36, 0.6), (69, 0.09, 0.30, 0.68), (74, 0.18, 0.35, 0.72),
                      (78, 0.24, 0.30, 0.52)], 0.65, drum_amount=0.23)
    chord_cue("final_lap", [(57, 0, 0.4, 0.57), (64, 0.065, 0.34, 0.68), (69, 0.14, 0.43, 0.74),
                            (72, 0.215, 0.4, 0.60), (81, 0.29, 0.41, 0.55)], 0.79, drum_amount=0.33)
    chord_cue("finish", [(52, 0, 0.50, 0.44), (64, 0, 0.38, 0.62), (68, 0.11, 0.38, 0.66),
                         (71, 0.22, 0.44, 0.63), (76, 0.33, 0.78, 0.7), (80, 0.35, 0.72, 0.45),
                         (83, 0.37, 0.68, 0.43), (88, 0.46, 0.58, 0.32)], 1.22, drum_amount=0.35)
    chord_cue("menu_move", [(65, 0, 0.102, 0.77), (77, 0.013, 0.108, 0.24)], 0.16, ceiling=0.47, bright=0.51)
    chord_cue("menu_confirm", [(60, 0, 0.17, 0.68), (67, 0.048, 0.18, 0.62),
                                (72, 0.092, 0.22, 0.58)], 0.36, ceiling=0.56)
    chord_cue("pause", [(67, 0, 0.16, 0.63), (60, 0.063, 0.21, 0.52)], 0.34, ceiling=0.48, bright=0.45)
    chord_cue("resume", [(60, 0, 0.15, 0.56), (67, 0.069, 0.20, 0.65)], 0.34, ceiling=0.50, bright=0.49)
    chord_cue("recover", [(51, 0, 0.3, 0.64), (55, 0.076, 0.25, 0.43), (62, 0.16, 0.26, 0.53)], 0.52, ceiling=0.58)
    for i in range(3):
        length = 0.31 + i * 0.036
        t = time(length)
        strike = spectral_noise(length, 200, 5800) * np.exp(-t * (21 - i * 2))
        low = np.sin(TAU * ((58 + i * 12) * t + 1.47 * (1 - np.exp(-32 * t)))) * np.exp(-t * 19)
        shell = sum(np.sin(TAU * f * t) * np.exp(-t * (14 + j * 4)) / (1 + j)
                    for j, f in enumerate([199 + i * 12, 387, 602 + i * 31, 983, 1801]))
        write_wav("contact_%d" % i, 0.47 * low + 0.66 * strike + 0.27 * shell)
    t = time(0.65)
    boost = spectral_noise(0.65, 450, 6700) * np.minimum(t * 17, 1) * np.exp(-t * 5)
    flame = spectral_noise(0.65, 170, 3200) * np.exp(-t * 23)
    p = TAU * (100 * t + 3.1 * (np.exp(3.1 * t) - 1))
    booster = flame * 0.41 + boost * 0.45 + np.sin(p) * np.minimum(t * 21, 1) * np.exp(-t * 8) * 0.2
    write_wav("boost", booster, 0.69)

    t = time(0.81)
    wind = spectral_noise(0.81, 600, 7700) * np.minimum(t * 14, 1) * np.exp(-t * 6)
    sub = spectral_noise(0.81, 125, 810) * np.minimum(t * 11, 1) * np.exp(-t * 8.4)
    turbine = TAU * (180 * t + 22 * (1 - np.exp(-4.1 * t)))
    sweep = (np.sin(turbine) + 0.16 * np.sin(turbine * 2.01)) * fade(t, 0.055, 0.20) * np.exp(-4.8 * t)
    stream = stereo(wind * 0.48 + sub * 0.38 + sweep * 0.28, -0.4)
    add(stream, wind[: -1540], 1540, 0.62, 0.62)
    add(stream, bell(71, 0.32, 0.46), round(0.13 * RATE), 0.27, 0.34)
    add(stream, bell(78, 0.39, 0.46), round(0.20 * RATE), -0.27, 0.37)
    write_wav("slipstream", stream, 0.62)


if __name__ == "__main__":
    render_score()
    render_vehicles()
    render_cues()
