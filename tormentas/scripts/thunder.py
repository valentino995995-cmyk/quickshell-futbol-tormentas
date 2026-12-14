#!/usr/bin/env python3
"""Trueno simulado: ruido filtrado (sin archivos externos). Uso: thunder.py [segundos]"""
import math, os, random, shutil, struct, subprocess, sys, wave

secs = float(sys.argv[1]) if len(sys.argv) > 1 else 2.5
sr = 22050
n = int(sr * secs)
out = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "tormentas-thunder.wav")
frames = []
last = 0.0
buf = []
for i in range(n):
    t = i / sr
    w = random.uniform(-1, 1)
    last = (last + 0.03 * w) / 1.03          # ruido marrón suave = retumbo grave
    env = min(1.0, t * 18) * math.exp(-t * 1.1)
    buf.append(max(-1.0, min(1.0, last * 3.4 * env)))
# un crack inicial corto y luego el retumbo
for i, v in enumerate(buf):
    if i < int(sr * 0.09):
        v += random.uniform(-0.5, 0.5) * (1 - i / (sr * 0.09)) * 0.6
    frames.append(struct.pack("<h", int(max(-1, min(1, v)) * 32767)))
with wave.open(out, "wb") as wf:
    wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(sr)
    wf.writeframes(b"".join(frames))
player = shutil.which("paplay") or shutil.which("pw-play") or shutil.which("aplay")
if player:
    try:
        subprocess.run([player, out], timeout=secs + 8,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass
