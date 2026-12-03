"""Render the original Campus Circuit retro score and stingers.

Run with Python 3 and the numpy and soundfile packages. The generated files in
sound/retro are the game assets. All three score stems share the same loop.
"""
from pathlib import Path

import numpy as np
import soundfile as sf

OUTPUT = Path(__file__).resolve().parent / "retro"
RATE = 32_000
BEAT = 12_800  # 150 BPM
TAU = 2 * np.pi
RNG = np.random.default_rng(24680)

# Bass roots and upper voicings. Bars 8–11 carry the bridge.
CHORDS = (
    (38, (53, 57, 60, 64)),  # Dm9
    (43, (53, 57, 59, 64)),  # G13
    (46, (53, 57, 60, 62)),  # Bbmaj9
    (48, (55, 60, 62, 64)),  # Cadd9
    (38, (53, 57, 60, 64)),  # Dm9
    (41, (52, 57, 60, 67)),  # Fmaj9
    (46, (53, 57, 60, 65)),  # Bbmaj9
    (45, (55, 57, 61, 64)),  # A7
    (43, (53, 57, 58, 62)),  # Gm9
    (46, (53, 57, 60, 65)),  # Bbmaj9
    (41, (52, 55, 57, 60)),  # Fmaj9
    (48, (52, 55, 60, 62)),  # Cadd9
)

# Positions and lengths are in sixteenth notes.
HOOK = (
    ((0, 74, 3), (3, 77, 1), (5, 81, 2), (8, 84, 3), (12, 81, 2), (14, 79, 2)),
    ((0, 76, 3), (4, 79, 2), (7, 83, 2), (10, 81, 1), (12, 74, 3)),
    ((1, 77, 2), (4, 81, 2), (7, 84, 2), (9, 86, 4), (14, 84, 2)),
    ((0, 79, 3), (4, 76, 2), (7, 74, 2), (10, 72, 4), (15, 76, 1)),
    ((0, 74, 3), (3, 77, 1), (5, 81, 2), (8, 84, 3), (12, 86, 2), (14, 89, 2)),
    ((0, 88, 4), (5, 84, 2), (8, 81, 3), (12, 79, 3)),
    ((0, 77, 2), (3, 81, 2), (6, 84, 2), (9, 82, 1), (11, 81, 1), (13, 77, 2)),
    ((0, 76, 3), (4, 73, 2), (7, 76, 2), (10, 81, 3), (14, 73, 2)),
)

BRIDGE = (
    ((0, 70, 5), (6, 74, 2), (9, 77, 5)),
    ((0, 81, 5), (6, 84, 2), (9, 82, 5), (15, 81, 1)),
    ((0, 79, 5), (6, 76, 2), (9, 81, 5)),
    ((0, 84, 4), (5, 79, 2), (8, 76, 3), (13, 74, 2)),
    ((0, 77, 5), (6, 81, 2), (9, 86, 5), (15, 88, 1)),
    ((0, 89, 4), (5, 88, 2), (8, 84, 3), (13, 81, 2)),
    ((0, 86, 5), (6, 84, 2), (9, 81, 5), (15, 82, 1)),
    ((0, 81, 2), (3, 76, 1), (6, 73, 2), (9, 76, 2), (12, 81, 3)),
)


def seconds(duration):
    return np.arange(round(duration * RATE)) / RATE


def envelope(time, attack, release):
    return np.minimum(time / attack, 1) * np.clip((time[-1] - time) / release, 0, 1)


def synth(note, duration, voice):
    """Band-limit the stepped chip waveforms before writing the game assets."""
    time = seconds(duration)
    freq = 440 * 2 ** ((note - 69) / 12)
    phase = TAU * freq * time
    if voice == "bass":
        wave = np.sin(phase) - 0.11 * np.sin(3 * phase) + 0.04 * np.sin(5 * phase)
        wave += 0.25 * np.sin(2 * phase) * np.exp(-11 * time)
        return wave * (0.72 + 0.28 * np.exp(-8 * time)) * envelope(time, 0.004, 0.038)

    if voice == "lead":
        phase -= 0.7 * (1 - np.exp(-63 * time))
        phase += 0.34 * np.sin(TAU * 5.8 * time) * np.clip((time - 0.09) * 4, 0, 1)
    duty = {"lead": 0.29, "harmony": 0.49, "arp": 0.18}[voice]
    wave = np.zeros_like(time)
    for harmonic in range(1, min(13, int(11_500 / freq) + 1)):
        amplitude = np.sin(np.pi * duty * harmonic) / harmonic
        wave += amplitude * np.cos(harmonic * phase) * np.exp(-harmonic * 0.036)
    if voice == "arp":
        wave *= np.exp(-13 * time)
    if voice == "harmony":
        wave *= 0.4 + 0.6 * np.exp(-5 * time)
    return wave * envelope(time, 0.006, min(0.07, duration * 0.6))


def drum(kind, variant=0):
    durations = {"kick": 0.28, "snare": 0.2, "hat": 0.09, "open": 0.23}
    time = seconds(durations[kind])
    noise = RNG.choice((-1.0, 1.0), (len(time) + 7) // 5)
    noise = np.interp(time * RATE / 5, np.arange(len(noise)), noise)
    if kind == "kick":
        phase = TAU * (48 * time + 1.6 * (1 - np.exp(-55 * time)))
        sound = (np.sin(phase) + 0.29 * np.sin(2 * phase) * np.exp(-31 * time))
        sound = sound * np.exp(-15 * time) + 0.23 * noise * np.exp(-119 * time)
    elif kind == "snare":
        phase = TAU * ((180 + variant * 7) * time + 0.45 * (1 - np.exp(-55 * time)))
        sound = 0.63 * noise * np.exp(-22 * time) + 0.55 * np.sin(phase) * np.exp(-36 * time)
    else:
        metal = sum(np.sin(TAU * f * time) for f in (3113, 5241, 8377)) * 0.12
        sound = (noise - np.roll(noise, 3) + metal) * np.exp(-(49 if kind == "hat" else 16) * time)
    return sound * envelope(time, 0.0015, 0.026)


def add(track, sample, frame, pan=0.0, gain=1.0):
    frame %= len(track)
    pan_angle = (pan + 1) * np.pi / 4
    stereo = (sample * gain)[:, None] * np.array([np.cos(pan_angle), np.sin(pan_angle)])
    first = min(len(stereo), len(track) - frame)
    track[frame:frame + first] += stereo[:first]
    track[:len(stereo) - first] += stereo[first:]


def score():
    core, drive, rush = (np.zeros((32 * 4 * BEAT, 2), dtype=np.float32) for _ in range(3))
    arrangement = list(range(8)) * 2 + [8, 9, 10, 11, 0, 5, 6, 7] + list(range(8))
    kit = {kind: [drum(kind, i) for i in range(4)] for kind in ("kick", "snare", "hat", "open")}
    for bar, chord_index in enumerate(arrangement):
        section, measure = divmod(bar, 8)
        root, chord = CHORDS[chord_index]

        def put(track, sample, step, pan, gain):
            add(track, sample, round((bar * 4 + step / 4) * BEAT), pan, gain)

        phrase = BRIDGE[measure] if section == 2 else HOOK[measure]
        for i, (step, note, length) in enumerate(phrase):
            # The second statement has a lower doubled response and a brighter coda.
            duration = length * 0.1 + 0.032
            lead = synth(note, duration, "lead")
            put(core, lead, step, -0.13, 0.27)
            put(core, lead, step + 1.51, 0.62, 0.049)
            if (section == 1 and i % 2 == 1) or (section == 3 and i % 2 == 0):
                put(drive, synth(note - 12, duration, "harmony"), step + 0.035, 0.35, 0.15)
            if i % 3 == 0 and note <= 86:
                put(rush, synth(note + 12, min(duration, 0.22), "arp"), step, -0.49, 0.12)

        bass_line = ((0, 0, 3), (4, 12, 1), (6, 7, 2), (8, 0, 2), (11, 12, 2), (14, 7, 2))
        if section == 2 and measure < 4:
            bass_line = ((0, 0, 6), (7, 7, 2), (10, 12, 3), (14, 7, 2))
        for step, interval, length in bass_line:
            put(core, synth(root + interval, length * 0.1, "bass"), step, 0, 0.16)

        stabs = (2, 7, 10, 15) if section != 2 else (0, 8, 12)
        for step in stabs:
            for voice, note in enumerate(chord):
                put(core, synth(note + 12, 0.19, "harmony"), step + voice * 0.055,
                    -0.59 + voice * 0.39, 0.061)
        for i, step in enumerate((1, 3, 5, 6, 9, 11, 13, 14)):
            note = chord[(i + measure) % len(chord)] + (24 if i % 3 == 2 else 12)
            put(rush, synth(note, 0.15, "arp"), step, -0.63 if i % 2 == 0 else 0.54, 0.135)
        for i, step in enumerate((0, 6, 9, 12)):
            note = chord[(i + 1) % len(chord)] + 12
            put(drive, synth(note, 0.3, "harmony"), step, 0.39 if i % 2 == 0 else -0.39, 0.12)

        kick_steps = (0, 6, 8, 11) if measure % 2 == 0 else (0, 7, 8, 14)
        if section == 2 and measure < 4:
            kick_steps = (0, 8)
        for i, step in enumerate(kick_steps):
            put(core, kit["kick"][0], step, 0, 0.15 if i % 2 == 0 else 0.10)
            put(drive, kit["kick"][1], step, 0, 0.065)
        for step in (4, 12):
            put(core, kit["snare"][bar % 4], step, -0.08, 0.11)
            put(drive, kit["snare"][(bar + 1) % 4], step + 0.06, 0.17, 0.095)
        for step in (2, 6, 10, 14):
            put(core, kit["hat"][step % 3], step, 0.56, 0.033)
            put(drive, kit["open" if step == 14 else "hat"][bar % 4], step + 0.10, -0.53, 0.054)
        for step in (1, 3, 7, 9, 11, 15):
            put(rush, kit["hat"][bar % 4], step, 0.42, 0.049)
        if measure in (3, 7):
            for step in (13, 14, 15):
                put(drive, kit["snare"][step % 4], step, (step - 14) * 0.39, 0.065)

    # Circular cross-channel echoes leave the stems seamless at the loop point.
    for name, stem in (("score", core), ("drive", drive), ("rush", rush)):
        dry = stem.copy()
        stem += 0.13 * np.roll(dry[:, ::-1], round(0.094 * RATE), axis=0)
        stem += 0.07 * np.roll(dry, round(0.149 * RATE), axis=0)
        # Match the standard score's loudness so the race cues remain clear.
        sf.write(OUTPUT / f"{name}.ogg", stem * 0.62, RATE, subtype="VORBIS")


CUES = {
    "move": ((0, 76, 0.055), (0.035, 81, 0.058)),
    "confirm": ((0, 74, 0.09), (0.064, 81, 0.09), (0.128, 86, 0.16)),
    "back": ((0, 81, 0.068), (0.057, 74, 0.11)),
    "countdown": ((0, 69, 0.14), (0, 81, 0.068)),
    "go": ((0, 74, 0.19), (0, 81, 0.19), (0.074, 86, 0.28), (0.074, 93, 0.12)),
    "lap": ((0, 74, 0.11), (0.073, 77, 0.11), (0.146, 81, 0.21)),
    "last_lap": ((0, 74, 0.12), (0.07, 77, 0.12), (0.14, 81, 0.12), (0.21, 86, 0.29),
                 (0, 50, 0.40), (0.21, 89, 0.29)),
    "finish": ((0, 81, 0.14), (0.09, 84, 0.14), (0.18, 86, 0.30)),
    "win": ((0, 74, 0.14), (0.09, 77, 0.14), (0.18, 81, 0.14), (0.27, 86, 0.35),
            (0.27, 65, 0.35), (0.27, 69, 0.35), (0.27, 89, 0.35)),
    "podium": ((0, 74, 0.16), (0.1, 77, 0.16), (0.20, 81, 0.30), (0.2, 65, 0.3)),
    "field": ((0, 81, 0.13), (0.105, 77, 0.13), (0.21, 74, 0.28), (0.21, 65, 0.28)),
    "coin": ((0, 88, 0.09), (0.05, 95, 0.16)),
    "item": ((0, 79, 0.11), (0.065, 86, 0.16)),
}


def stingers():
    for name, notes in CUES.items():
        size = round((max(start + duration for start, _, duration in notes) + 0.13) * RATE)
        track = np.zeros((size, 2), dtype=np.float32)
        for i, (start, note, duration) in enumerate(notes):
            wave = synth(note, duration, "lead" if note >= 69 else "harmony")
            pan = -0.21 if i % 2 == 0 else 0.21
            add(track, wave, round(start * RATE), pan, 0.56)
            add(track, wave, round((start + 0.106) * RATE), -pan, 0.085)
        wave_peak = np.max(np.abs(track))
        sf.write(OUTPUT / f"{name}.wav", track * (0.66 / wave_peak), RATE, subtype="PCM_16")


if __name__ == "__main__":
    OUTPUT.mkdir(exist_ok=True)
    score()
    stingers()
