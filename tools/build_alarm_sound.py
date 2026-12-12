#!/usr/bin/env python3
"""Writes App/Resources/AlarmRing.wav: the app's own 1-minute alarm sound (012 Story 3). Pure synthesis, no
third-party audio. Four rising beeps, then a pause, repeated for 60 seconds."""
import math, struct, sys, wave

RATE, SECONDS = 16000, 60
out = sys.argv[1] if len(sys.argv) > 1 else "App/Resources/AlarmRing.wav"

def sample(t):
    t %= 2.0  # one phrase every 2 seconds: beep at 0, 0.25, 0.5, 0.75 s, each 0.15 s
    for i, freq in enumerate((880, 988, 1109, 1319)):
        d = t - i * 0.25
        if 0 <= d < 0.15:
            return 0.6 * math.sin(2 * math.pi * freq * d) * min(1, d / 0.01, (0.15 - d) / 0.01)
    return 0.0

with wave.open(out, "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes(b"".join(struct.pack("<h", int(sample(n / RATE) * 32767)) for n in range(RATE * SECONDS)))
