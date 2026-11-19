"""Render the original grandstand cheer using synthetic voices and claps."""
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 44100
rng = np.random.default_rng(18)
out = np.zeros(round(2.2 * RATE))
for i in range(23):
    start = round((0.04 + rng.uniform(0, 0.63)) * RATE)
    t = np.arange(round(rng.uniform(0.40, 1.21) * RATE)) / RATE
    f0 = rng.uniform(125, 330)
    phase = 2 * np.pi * (f0 * t + rng.uniform(3, 13) * (1 - np.exp(-8 * t)) - t**2 * 18)
    phase += rng.uniform(.3, 1) * np.sin(t * rng.uniform(35, 52))
    formants = rng.uniform(700, 1080), rng.uniform(1230, 1780), rng.uniform(2250, 3130)
    voice = np.zeros(t.size)
    for n in range(1, 18):
        weights = sum(np.exp(-((f0 * n - formant) / width) ** 2)
                      for formant, width in zip(formants, [270, 470, 620]))
        voice += np.sin(phase * n + rng.uniform(-np.pi, np.pi)) * (0.14 + weights) / n
    breath = signal.sosfilt(signal.butter(2, (550, 3200), "bandpass", fs=RATE, output="sos"), rng.standard_normal(t.size))
    envelope = np.minimum(t * 14, 1) * np.minimum((t[-1] - t) * 5, 1)
    envelope *= 0.77 + 0.23 * np.sin(t * rng.uniform(12, 39) + i)
    out[start:start + t.size] += (voice + breath * 0.08) * envelope * rng.uniform(0.12, 0.23)

for i in range(28):
    start = round((.05 + rng.beta(1.8, 2.8) * 1.66) * RATE)
    t = np.arange(round(.18 * RATE)) / RATE
    noise = signal.sosfilt(signal.butter(2, (650, 4500), "bandpass", fs=RATE, output="sos"), rng.standard_normal(t.size))
    hit = noise * np.minimum(t * 650, 1) * np.exp(-t * rng.uniform(44, 89))
    out[start:start + t.size] += hit * rng.uniform(.05, .15)

for seconds, gain in ((0.034, 0.24), (0.089, .19), (.148, .12), (.291, .08)):
    delay = round(seconds * RATE)
    out[delay:] += out[:-delay] * gain
out = signal.sosfilt(signal.butter(2, (130, 4200), "bandpass", fs=RATE, output="sos"), out)
out *= np.minimum(np.arange(out.size) / 2050, 1) * np.minimum(np.arange(out.size)[::-1] / 5400, 1)
clip = np.tanh(out * 1.9)
wavfile.write(Path(__file__).with_name("grandstand.wav"), RATE, np.round(clip * (24900 / np.max(np.abs(clip)))).astype("<i2"))
