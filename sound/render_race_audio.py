"""Render the original Campus Circuit race cues. Run with python3 and NumPy/SciPy."""

import numpy as np

from render_audio import ROOT, TAU, bell, drum, fade, hz, keyboard, pluck, time, write_wav
from render_item_audio import air, layer, metallic, sweep


def mix(duration, *layers):
    samples = np.zeros(time(duration).size)
    for voice, offset, gain in layers:
        layer(samples, voice, offset, gain)
    return samples


def brass(note, duration):
    """A short synth-brass voice with a bright attack and a softer sustain."""
    t = time(duration)
    phase = TAU * hz(note) * t - 0.45 * (1 - np.exp(-38 * t))
    bends = phase + 0.12 * np.sin(TAU * 5.4 * t) * np.minimum(t * 4, 1)
    body = np.sin(bends) + 0.34 * np.sin(2 * bends + 0.41) + 0.18 * np.sin(3 * bends)
    edge = (0.13 * np.sin(5 * bends) + 0.08 * np.sin(7 * bends + 0.2)) * np.exp(-12 * t)
    breath = 0.10 * air(duration, 900, 3500, attack=0.015, decay=11)
    return (body + edge + breath) * (0.67 + 0.33 * np.exp(-4.5 * t)) * fade(t, 0.022, 0.15)


def chime(notes, step, duration):
    layers = [(bell(note, duration - i * step, 0.63), i * step, 0.85 ** i)
              for i, note in enumerate(notes)]
    return mix(duration, *layers)


def fanfare(notes, chord, accents, duration):
    """One lead, a tucked-in harmony, and a dry snare/kick arrangement."""
    parts = [(brass(note, length), beat, 0.65) for note, beat, length in notes]
    for note in chord:
        parts.append((brass(note, duration - 0.07), 0.03, 0.13))
        parts.append((keyboard(note + 12, duration - 0.09), 0.05, 0.11))
    for beat, kind, gain in accents:
        parts.append((drum(kind), beat, gain))
    samples = mix(duration, *parts)
    # Keep a restrained pair of early reflections. No wrap into the next cue.
    dry = samples.copy()
    layer(samples, dry, 0.041, 0.12)
    layer(samples, dry, 0.083, 0.05)
    return samples


def drift_charge(note, stage):
    duration = 0.22 + 0.045 * stage
    pitch = hz(note)
    crackle = air(duration, 2400, 8700, attack=0.012, decay=14)
    return mix(duration,
               (sweep(0.13, pitch * 0.65, pitch * 1.13, 8, 0.32), 0, 0.54),
               (bell(note, duration - 0.046, 0.74), 0.046, 0.76),
               (bell(note + 7, duration - 0.081, 0.40), 0.081, 0.17 * stage),
               (crackle, 0, 0.40 + 0.13 * stage))


def hard_landing(variant=0):
    shift = 19 * variant
    return mix(0.30,
               (sweep(0.28, 128 + shift, 57 + shift, 17, 0.22), 0, 0.87),
               (drum("tom", variant), 0.015, 0.55),
               (air(0.21, 210, 3200, attack=0.005, decay=17), 0, 0.79),
               (metallic(0.19, 288 + shift * 2), 0.044, 0.22))


def battle_hit(variant=0):
    return mix(0.37,
               (drum("kick"), 0.011, 0.75),
               (metallic(0.36, 178 + 37 * variant), 0, 0.52),
               (air(0.34, 250, 5400, attack=0.006, decay=15), 0.007, 0.95),
               (sweep(0.21, 540 - 72 * variant, 164, 10, 0.49), 0.032, 0.49))


def render():
    (ROOT / "race").mkdir(exist_ok=True)
    sounds = {}
    clicks = []
    for i, onset in enumerate([0, 0.071, 0.139, 0.201, 0.258, 0.310, 0.358, 0.402, 0.448]):
        clicks.append((pluck([73, 78, 76, 81][i % 4], 0.074), onset, 0.53 + i * 0.043))
        clicks.append((air(0.046, 1650, 4900, attack=0.003, decay=35), onset, 0.37))
    sounds["roulette"] = mix(0.56, *clicks)
    sounds["item_ready"] = mix(0.31,
                               (chime([76, 83, 90], 0.038, 0.31), 0, 0.72),
                               (metallic(0.22, 528), 0, 0.34))
    sounds["drift_ready"] = drift_charge(74, 1)
    sounds["drift_full"] = drift_charge(78, 2)
    sounds["drift_max"] = drift_charge(83, 3)
    sounds["drift_release"] = mix(0.32,
                                  (sweep(0.29, 248, 1054, 7, 0.56), 0, 0.65),
                                  (air(0.30, 390, 6500, attack=0.008, decay=11), 0.010, 0.99),
                                  (drum("kick"), 0.011, 0.55))
    sounds["boost_pad"] = mix(0.46,
                              (sweep(0.40, 236, 911, 5, 0.68), 0.016, 0.74),
                              (sweep(0.33, 167, 491, 9, 0.34), 0, 0.52),
                              (air(0.41, 145, 6400, attack=0.026, decay=7), 0.035, 0.79),
                              (pluck(82, 0.16), 0.088, 0.23))
    sounds["takeoff"] = mix(0.31,
                            (sweep(0.25, 177, 526, 7, 0.39), 0.033, 0.81),
                            (drum("tom", 2), 0, 0.55),
                            (air(0.29, 540, 4900, attack=0.029, decay=9), 0.017, 0.74))
    sounds["glider_open"] = mix(0.52,
                                (metallic(0.19, 336), 0.01, 0.34),
                                (air(0.37, 280, 4400, attack=0.068, decay=4), 0.035, 0.76),
                                (air(0.25, 710, 7200, attack=0.043, decay=8), 0.18, 0.35),
                                (sweep(0.27, 580, 318, 7, 0.12), 0.21, 0.24))
    sounds["hard_landing"] = hard_landing()
    sounds["hard_landing_alt"] = hard_landing(1)
    sounds["offroad"] = mix(0.43,
                             (air(0.38, 130, 1900, attack=0.016, decay=5), 0, 0.87),
                             (air(0.23, 710, 4650, attack=0.011, decay=11), 0.038, 0.65),
                             (sweep(0.39, 122, 63, 6, 0.30), 0, 0.46))
    sounds["low_count"] = mix(0.29,
                               (sweep(0.24, 409, 389, 7, 0.32), 0, 0.66),
                               (metallic(0.28, 405), 0, 0.44),
                               (air(0.080, 1500, 3700, attack=0.006, decay=32), 0, 0.32))

    sounds["finish_win"] = fanfare(
        [(76, 0, 0.25), (81, 0.15, 0.23), (83, 0.31, 0.30), (88, 0.51, 0.63)],
        [52, 59, 68], [(0, "kick", 0.65), (0.16, "snare", 0.32), (0.51, "snare", 0.48)], 1.23)
    sounds["finish_podium"] = fanfare(
        [(73, 0, 0.31), (77, 0.22, 0.33), (82, 0.40, 0.52)],
        [54, 61, 65], [(0, "kick", 0.51), (0.40, "snare", 0.39)], 1.0)
    sounds["finish_field"] = fanfare(
        [(78, 0, 0.27), (74, 0.14, 0.32), (76, 0.38, 0.49)],
        [52, 57, 64], [(0.014, "tom", 0.40), (0.37, "kick", 0.38)], 0.94)
    sounds["last_lap"] = fanfare(
        [(73, 0, 0.23), (78, 0.11, 0.21), (86, 0.24, 0.41), (81, 0.52, 0.31)],
        [52, 62, 68], [(0, "kick", 0.55), (0.23, "snare", 0.5)], 0.89)
    sounds["wrong_way"] = mix(0.47,
                              (sweep(0.17, 705, 521, 4, 0.34), 0, 0.83),
                              (sweep(0.18, 580, 416, 4, 0.41), 0.23, 0.72),
                              (metallic(0.18, 411), 0.25, 0.35))
    sounds["battle_hit"] = battle_hit()
    sounds["battle_hit_alt"] = battle_hit(1)
    sounds["battle_win"] = fanfare(
        [(68, 0, 0.27), (75, 0.16, 0.26), (80, 0.31, 0.36), (87, 0.53, 0.65)],
        [51, 58, 65], [(0, "tom", 0.63), (0.15, "tom", 0.50), (0.52, "snare", 0.56)], 1.25)

    t = time(0.49)
    splash = air(0.49, 450, 6550, attack=0.018, decay=5.5)
    splash *= 0.82 + 0.18 * np.cos(TAU * (30 * t + 26 * t * t))
    sounds["splash"] = mix(0.52,
                           (splash, 0, 0.98),
                           (air(0.28, 160, 1100, attack=0.009, decay=10), 0, 1.04),
                           (sweep(0.16, 361, 168, 14, 0.23), 0.065, 0.32),
                           (sweep(0.14, 513, 239, 15, 0.14), 0.17, 0.23))
    sounds["item_block"] = mix(0.40,
                                (metallic(0.39, 431), 0.014, 0.70),
                                (sweep(0.20, 790, 1200, 10, 0.40), 0.038, 0.50),
                                (air(0.23, 1350, 6300, attack=0.005, decay=19), 0.010, 0.63))
    sounds["menu_back"] = mix(0.19,
                               (pluck(81, 0.12), 0, 0.35),
                               (sweep(0.16, 620, 276, 12, 0.10), 0.018, 0.59))

    # Global cues leave headroom for the runtime mixer; per-player panning works on mono sources.
    for name, samples in sounds.items():
        write_wav(f"race/{name}", samples, ceiling=0.64 if name in {"roulette", "menu_back"} else 0.72)


if __name__ == "__main__":
    render()
