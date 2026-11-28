"""Render the original mono item sounds using the same tools as render_audio.py."""
import numpy as np

from render_audio import RATE, ROOT, TAU, bell, drum, fade, hz, pluck, spectral_noise, time, write_wav


def layer(mix, sample, offset, gain):
    start = round(offset * RATE)
    end = min(len(mix), start + len(sample))
    mix[start:end] += sample[:end - start] * gain


def sweep(duration, start, end, decay=3.0, edge=0.22):
    t = time(duration)
    phase = TAU * (start * t + (end - start) * t * t / (2 * duration))
    tone = np.sin(phase) + edge * np.sin(phase * 2.013 + 0.17)
    return tone * np.exp(-decay * t) * fade(t, 0.008, min(0.07, duration * 0.5))


def air(duration, low, high, attack=0.014, decay=10):
    t = time(duration)
    return spectral_noise(duration, low, high) * np.exp(-decay * t) * fade(t, attack, 0.035)


def metallic(duration, fundamental):
    t = time(duration)
    modes = [(1.0, 1.0), (1.48, 0.56), (2.21, 0.37), (3.91, 0.18), (5.41, 0.1)]
    tone = sum(gain * np.sin(TAU * fundamental * ratio * t) * np.exp(-t * (9 + ratio * 7))
               for ratio, gain in modes)
    return tone * fade(t, 0.003, 0.06)


def shell(duration, start, end):
    t = time(duration)
    tap = metallic(duration, start * 0.83)
    lift = sweep(duration, start, end, 8, 0.34) * (0.74 + 0.26 * np.cos(TAU * 48 * t))
    return 0.62 * lift + 0.28 * tap + 0.32 * air(duration, 700, 6200)


def render():
    (ROOT / "items").mkdir(exist_ok=True)
    sounds = {}

    sounds["drop"] = np.zeros(time(0.24).size)
    layer(sounds["drop"], sweep(0.13, 620, 245, 13), 0, 0.87)
    layer(sounds["drop"], drum("tom"), 0.065, 0.60)
    layer(sounds["drop"], air(0.16, 470, 3200, decay=18), 0.038, 0.45)

    sounds["shell"] = shell(0.30, 340, 860)
    sounds["seeker"] = shell(0.34, 440, 1030)
    layer(sounds["seeker"], sweep(0.24, 970, 580, 10), 0.07, 0.43)
    sounds["spiny"] = np.zeros(time(0.57).size)
    layer(sounds["spiny"], shell(0.4, 200, 306), 0, 0.62)
    layer(sounds["spiny"], sweep(0.50, 126, 425, 3.5, 0.58), 0.031, 0.9)
    layer(sounds["spiny"], metallic(0.43, 487), 0.13, 0.37)

    sounds["fuse"] = np.zeros(time(0.38).size)
    layer(sounds["fuse"], metallic(0.21, 255), 0, 0.91)
    layer(sounds["fuse"], air(0.31, 1400, 8000, attack=0.045, decay=6), 0.033, 0.69)
    layer(sounds["fuse"], metallic(0.12, 480), 0.16, 0.31)

    t = time(0.63)
    sounds["rocket"] = (
        0.73 * sweep(0.63, 134, 520, 2.8, 0.58)
        + 0.39 * sweep(0.63, 65, 184, 2.8, 0.30)
        + 1.15 * air(0.63, 185, 5800, attack=0.054, decay=4.4)
    ) * (0.78 + 0.22 * np.cos(TAU * 16 * t))

    sounds["ink"] = np.zeros(time(0.44).size)
    for i in range(3):
        layer(sounds["ink"], sweep(0.16, 520 + i * 71, 216 + i * 16, 10, 0.63), i * 0.062, 0.72 - i * 0.16)
        layer(sounds["ink"], air(0.17, 300, 2200, decay=10), i * 0.062 + 0.007, 0.75 - i * 0.16)

    t = time(0.55)
    crackle = air(0.55, 420, 8700, attack=0.008, decay=9)
    sounds["lightning"] = 1.5 * crackle * (0.6 + 0.4 * np.cos(TAU * 83 * t))
    sounds["lightning"] += 0.72 * sweep(0.55, 318, 47, 7, 0.49)
    layer(sounds["lightning"], drum("kick"), 0.037, 0.77)

    sounds["star"] = np.zeros(time(0.68).size)
    for i, note in enumerate([72, 79, 81, 86]):
        layer(sounds["star"], bell(note, 0.29, 0.87), i * 0.074, 0.48)
    layer(sounds["star"], air(0.51, 4300, 9900, attack=0.046, decay=7), 0.08, 0.21)

    sounds["fire"] = 0.6 * sweep(0.29, 440, 155, 11, 0.32) + 1.11 * air(0.29, 470, 6600, decay=9)
    t = time(0.40)
    sounds["boomerang"] = (0.71 * air(0.40, 550, 5900, attack=0.032, decay=7)
                           + 0.39 * sweep(0.40, 735, 310, 8, 0.35)) * (0.60 + 0.40 * np.cos(TAU * 26 * t))

    sounds["snap"] = np.zeros(time(0.31).size)
    layer(sounds["snap"], sweep(0.17, 160, 540, 10, 0.73), 0, 0.65)
    layer(sounds["snap"], metallic(0.22, 428), 0.087, 0.7)
    layer(sounds["snap"], air(0.22, 480, 4500, decay=20), 0.087, 0.62)

    t = time(0.51)
    pulse = TAU * (202 * t + 2.8 * (1 - np.exp(-32 * t)))
    buzz = sum(np.sin(pulse * mode) / mode for mode in [1, 2, 3, 5, 6, 8])
    bell_ring = metallic(0.51, 362)
    sounds["horn"] = (np.tanh(buzz * 1.6) * np.exp(-7 * t) * fade(t, 0.010, 0.1)
                      + 0.34 * bell_ring + 0.44 * air(0.51, 700, 4200, decay=9))

    sounds["kit"] = np.zeros(time(0.44).size)
    for i, note in enumerate([67, 72, 76, 79, 86]):
        layer(sounds["kit"], pluck(note, 0.22), i * 0.041, 0.5)
    layer(sounds["kit"], metallic(0.31, 580), 0.175, 0.3)

    sounds["coin"] = np.zeros(time(0.31).size)
    layer(sounds["coin"], metallic(0.31, hz(81)), 0, 0.60)
    layer(sounds["coin"], bell(84, 0.21, 0.78), 0.040, 0.47)

    t = time(0.48)
    gliss = TAU * (344 * t + 78 * t * t) + 0.71 * np.sin(TAU * t * 7)
    sounds["ghost"] = (0.58 * np.sin(gliss) + 0.26 * np.sin(gliss * 2.01)) * np.exp(-4.2 * t) * fade(t, 0.05, 0.16)
    sounds["ghost"] += 0.42 * air(0.48, 550, 5900, attack=0.07, decay=6)

    sounds["hop"] = 0.6 * sweep(0.28, 190, 885, 9, 0.41) + 0.79 * air(0.28, 345, 5800, attack=0.024)

    sounds["boost_relay"] = np.zeros(time(0.40).size)
    layer(sounds["boost_relay"], sweep(0.31, 260, 570, 6, 0.37), 0, 0.84)
    layer(sounds["boost_relay"], bell(77, 0.26, 0.76), 0.10, 0.61)
    layer(sounds["boost_relay"], air(0.34, 230, 4600, attack=0.042, decay=8), 0.025, 0.58)

    sounds["trick"] = np.zeros(time(0.39).size)
    layer(sounds["trick"], sweep(0.20, 490, 1060, 8, 0.38), 0, 0.54)
    layer(sounds["trick"], pluck(81, 0.15), 0.06, 0.63)
    layer(sounds["trick"], pluck(86, 0.17), 0.135, 0.55)
    layer(sounds["trick"], air(0.28, 870, 7600, attack=0.03, decay=9), 0.04, 0.63)

    sounds["warning"] = np.zeros(time(0.48).size)
    layer(sounds["warning"], sweep(0.14, 650, 570, 5, 0.33), 0, 0.76)
    layer(sounds["warning"], sweep(0.19, 880, 760, 4, 0.33), 0.18, 0.71)
    layer(sounds["warning"], metallic(0.22, 566), 0.18, 0.31)

    sounds["guard"] = np.zeros(time(0.38).size)
    layer(sounds["guard"], metallic(0.37, 584), 0, 0.75)
    layer(sounds["guard"], sweep(0.16, 1070, 1340, 15, 0.45), 0.044, 0.64)
    layer(sounds["guard"], air(0.21, 2590, 7010, attack=0.01, decay=15), 0.063, 0.63)

    sounds["impact"] = 0.69 * metallic(0.35, 247) + 0.88 * air(0.35, 200, 5300, decay=15)
    layer(sounds["impact"], drum("tom", 1), 0, 0.55)
    sounds["slip"] = 0.63 * sweep(0.35, 640, 170, 6, 0.56) + 0.72 * air(0.35, 380, 7600, decay=12)
    layer(sounds["slip"], metallic(0.19, 215), 0.061, 0.36)
    sounds["scorch"] = 0.76 * sweep(0.34, 440, 170, 9, 0.42) + 1.33 * air(0.34, 320, 6500, decay=11)
    layer(sounds["scorch"], metallic(0.21, 310), 0.01, 0.27)

    t = time(0.64)
    sounds["blast"] = 0.72 * air(0.64, 66, 770, decay=5.9) + 1.1 * air(0.64, 250, 4300, decay=10)
    sounds["blast"] += 0.43 * np.sin(TAU * (46 * t + 2.3 * (1 - np.exp(-28 * t)))) * np.exp(-10 * t)
    layer(sounds["blast"], drum("kick"), 0, 0.75)

    for name, samples in sounds.items():
        write_wav(f"items/{name}", samples, ceiling=0.70)


if __name__ == "__main__":
    render()
