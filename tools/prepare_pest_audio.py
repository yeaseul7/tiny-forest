"""벌레 미니게임 전용 원본 효과음을 32 kHz 모노 PCM으로 굽는다."""

import array
import math
from pathlib import Path
import random
import sys
import wave


RATE = 32000
OUTPUT = Path(__file__).resolve().parents[1] / "assets/audio/pests"
TAU = math.tau


def bed(seconds):
    return [0.0] * round(seconds * RATE)


def strike(sound, at, hz, level, decay, modes, attack=0.005):
    """부드러운 말렛이 닿은 뒤 각 공명 성분이 서로 다른 속도로 감쇠한다."""
    start = round(at * RATE)
    count = min(len(sound) - start, round(7 * decay * RATE))
    for ratio, weight, sustain in modes:
        frequency = hz * ratio
        if frequency > 3600:
            continue
        for i in range(count):
            t = i / RATE
            envelope = (1 - math.exp(-t / attack)) * math.exp(-t / (decay * sustain))
            sound[start + i] += level * weight * envelope * math.sin(TAU * frequency * t)


WOOD = [(1, 1, 1), (1.99, 0.11, 0.6), (3.96, 0.31, 0.36), (5.62, 0.07, 0.15)]
BELL = [(1, 1, 1), (2.40, 0.22, 0.68), (3.02, 0.12, 0.47)]


def leaf(sound, at, duration, level, rng, flutter=True):
    """겹친 잎의 짧은 마찰과 공기의 둥근 스윙을 대역 제한 잡음으로 분리한다."""
    start = round(at * RATE)
    length = round(duration * RATE)
    slow = fast = smooth = 0.0
    phase = rng.random() * TAU
    for i in range(min(length, len(sound) - start)):
        x = i / length
        noise = rng.uniform(-1, 1)
        fast += (0.28 if flutter else 0.17) * (noise - fast)
        slow += 0.064 * (noise - slow)
        smooth += 0.42 * (fast - slow - smooth)
        envelope = math.sin(math.pi * x) ** 1.35
        if flutter:
            envelope *= 0.28 + 0.72 * math.sin(phase + 12 * x + 7 * x * x) ** 2
        sound[start + i] += level * smooth * envelope


def pop(sound, at, hz, level):
    start = round(at * RATE)
    for i in range(min(round(0.10 * RATE), len(sound) - start)):
        t = i / RATE
        phase = TAU * hz * (t + 0.016 * (1 - math.exp(-t / 0.016)))
        sound[start + i] += level * (1 - math.exp(-t / 0.003)) * math.exp(-t / 0.018) * math.sin(phase)


def save(name, sound, peak):
    gain = peak / max(abs(x) for x in sound)
    pcm = array.array("h")
    for i, sample in enumerate(sound):
        fade = min(1, (len(sound) - 1 - i) / (RATE * 0.014))
        pcm.append(round(32767 * sample * gain * fade))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUTPUT / (name + ".wav")), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", ""))
        file.writeframes(pcm.tobytes())


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for take, (lower, upper, spacing) in enumerate([
        (293.66, 369.99, 0.118), (329.63, 440.00, 0.133),
        (369.99, 440.00, 0.110), (293.66, 392.00, 0.127),
    ], start=1):
        rng = random.Random(170 + take)
        sound = bed(0.39 + 0.012 * take)
        leaf(sound, 0, 0.102, 0.88, rng)
        leaf(sound, 0.041, 0.096, 0.48, rng)
        pop(sound, 0.071, 400 + 13 * take, 0.24)
        strike(sound, 0.079, lower, 0.32, 0.041, WOOD)
        strike(sound, 0.079 + spacing, upper, 0.30, 0.053, WOOD)
        save(f"appear_{take}", sound, 0.48)

        sound = bed(0.135 + 0.006 * take)
        leaf(sound, 0, 0.078 + 0.002 * take, 0.96, rng, flutter=False)
        strike(sound, 0.038 + 0.002 * take, 510 + 19 * take, 0.22, 0.016, WOOD, 0.002)
        strike(sound, 0.041 + 0.002 * take, 317 + 11 * take, 0.14, 0.021, WOOD)
        save(f"swing_{take}", sound, 0.43)

        sound = bed(0.57 + 0.015 * take)
        pop(sound, 0.059, 355 + 13 * take, 0.25)
        for at, hz, level, decay in [(0.072, lower, 0.51, 0.066),
                                     (0.072 + spacing, upper, 0.43, 0.072),
                                     (0.11 + 1.65 * spacing, upper * 1.25, 0.48, 0.081)]:
            strike(sound, at, hz, level, decay, WOOD)
        save(f"catch_{take}", sound, 0.55)

    sound = bed(0.36)
    leaf(sound, 0.047, 0.19, 0.85, random.Random(19))
    strike(sound, 0.062, 392.0, 0.34, 0.045, WOOD)
    strike(sound, 0.164, 293.66, 0.27, 0.055, WOOD)
    save("escape", sound, 0.42)

    sound = bed(1.09)
    for at, hz, level, decay in [(0, 293.66, 0.42, 0.094), (0.161, 369.99, 0.42, 0.10),
                                 (0.319, 440, 0.46, 0.11), (0.536, 587.33, 0.43, 0.13)]:
        strike(sound, at, hz, level, decay, WOOD)
    strike(sound, 0.541, 369.99, 0.19, 0.13, WOOD)
    strike(sound, 0.549, 293.66, 0.23, 0.15, WOOD)
    strike(sound, 0.550, 880.0, 0.085, 0.14, BELL, 0.011)
    save("protected", sound, 0.57)

    sound = bed(0.128)
    strike(sound, 0, 475, 0.32, 0.027, WOOD)
    leaf(sound, 0, 0.032, 0.28, random.Random(72))
    save("wood_tick", sound, 0.46)


if __name__ == "__main__":
    main()
