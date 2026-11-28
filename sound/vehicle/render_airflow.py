"""Render the original, seamless vehicle wind loop. Requires NumPy."""

from pathlib import Path
import wave

import numpy as np

RATE = 32_000
SECONDS = 4
SAMPLES = RATE * SECONDS


def soft_band(bins, low, high):
    """Smooth band edges avoid ringing and abrupt frequency transitions."""
    return (1 - np.exp(-((bins / low) ** 4))) * np.exp(-((bins / high) ** 2))


def unit_rms(samples):
    return samples / np.sqrt(np.mean(samples**2))


def render():
    rng = np.random.default_rng(80_549)
    phase = np.arange(SAMPLES) * 2 * np.pi / SAMPLES
    bins = np.fft.rfftfreq(SAMPLES, 1 / RATE)

    def air(low, high):
        # The transform treats the entire four-second bed as one period.
        noise = np.fft.rfft(rng.standard_normal(SAMPLES))
        return unit_rms(np.fft.irfft(noise * soft_band(bins, low, high), n=SAMPLES))

    # Overlapping bands add chassis resonance, turbulent air and canopy hiss.
    buffeting = 1 + 0.15 * np.sin(phase * 5) + 0.13 * np.sin(phase * 11 + 1.1)
    gust = 1 + 0.11 * np.sin(phase * 3 + 0.6) + 0.12 * np.sin(phase * 7)
    body = air(90, 430) * buffeting * 0.48
    motion = air(285, 1400) * gust * 0.50
    spray = air(1100, 4650) * (2.0 - gust) * 0.22
    samples = np.tanh((body + motion + spray) * 0.36)
    samples -= samples.mean()
    samples *= (10 ** (-3.0 / 20.0)) / np.abs(samples).max()
    return np.rint(samples * 32767).astype("<i2")


def main():
    destination = Path(__file__).with_name("airflow.wav")
    with wave.open(str(destination), "wb") as output:
        output.setparams((1, 2, RATE, SAMPLES, "NONE", ""))
        output.writeframes(render().tobytes())


if __name__ == "__main__":
    main()
