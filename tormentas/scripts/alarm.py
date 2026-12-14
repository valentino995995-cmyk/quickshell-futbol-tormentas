#!/usr/bin/env python3
"""Alarma: usa alarm_custom.wav si existe (ej. alarma de YouTube del usuario);
si no, genera una sirena. Luego voz es-PE con espeak-ng si está disponible.
Uso: alarm.py [segundos] [texto a hablar]
"""
import math, os, pathlib, shutil, struct, subprocess, sys, wave

secs = int(sys.argv[1]) if len(sys.argv) > 1 else 8
text = sys.argv[2] if len(sys.argv) > 2 else "Alerta de tormenta. Busca refugio y aléjate del río Chira."
secs = max(2, min(25, secs))
sr = 22050
out = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "tormentas-alarm.wav")
custom = pathlib.Path(__file__).with_name("alarm_custom.wav")

played = False
if custom.exists():
    try:
        with wave.open(str(custom), "rb") as w:
            nch, sw, csr = w.getnchannels(), w.getsampwidth(), w.getframerate()
            raw = w.readframes(w.getnframes())
        vals = struct.unpack(f"<{len(raw)//2}h", raw)
        if nch > 1:
            vals = [sum(vals[i:i+nch]) // nch for i in range(0, len(vals), nch)]
        if csr != sr:  # remuestreo lineal simple
            step = csr / sr
            vals = [vals[int(i * step)] for i in range(int(len(vals) / step))]
        need = sr * secs
        seg = (vals * (need // max(1, len(vals)) + 1))[:need] if vals else []
        with wave.open(out, "wb") as wf:
            wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(sr)
            wf.writeframes(struct.pack(f"<{len(seg)}h", *seg))
        played = True
    except Exception:
        played = False

if not played:
    frames = []
    n = sr * secs
    for i in range(n):
        t = i / sr
        phase = t % 1.0
        freq = 650 + 500 * (phase if phase < 0.5 else 1 - phase) * 2 / 2
        env = min(1.0, t * 8) * min(1.0, (secs - t) * 8)
        v = math.sin(2 * math.pi * freq * t) * 0.35 * max(0.0, env)
        frames.append(struct.pack("<h", int(v * 32767)))
    with wave.open(out, "wb") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(sr)
        wf.writeframes(b"".join(frames))

# Anti-duplicado: si ya suena una alarma, se corta y suena solo la nueva
pidfile = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "tormentas-alarm.pid")
try:
    with open(pidfile) as fh:
        os.kill(int(fh.read().strip()), 15)
except Exception:
    pass
player = shutil.which("paplay") or shutil.which("pw-play") or shutil.which("aplay")
if player:
    try:
        _proc = subprocess.Popen([player, out], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            with open(pidfile, "w") as fh:
                fh.write(str(_proc.pid))
        except Exception:
            pass
        _proc.wait(timeout=secs + 8)
    except Exception:
        pass
# (a pedido del usuario: sin voz, solo la alarma)
