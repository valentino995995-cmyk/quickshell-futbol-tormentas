#!/usr/bin/env python3
"""Atajo Win+P (Global): escucha Super+P en el teclado y alterna la tarjeta del clima.
Pasivo (no captura las teclas): no interfiere con otros atajos.
"""
import os, select, subprocess, time
from evdev import InputDevice, ecodes, list_devices

TOGGLE = os.path.expanduser("~/.config/quickshell/tormentas/scripts/toggle.sh")

def keyboards():
    devs = []
    for path in list_devices():
        try:
            d = InputDevice(path)
            keys = d.capabilities().get(ecodes.EV_KEY, [])
            if ecodes.KEY_P in keys and (ecodes.KEY_LEFTMETA in keys or ecodes.KEY_RIGHTMETA in keys):
                devs.append(d)
        except Exception:
            pass
    return devs

def main():
    while True:
        devs = keyboards()
        print(f"Win+P: escuchando en {len(devs)} teclado(s)", flush=True)
        if not devs:
            time.sleep(10)
            continue
        meta, last = {}, 0.0
        fdmap = {d.fd: d for d in devs}
        try:
            while True:
                r, _, _ = select.select(list(fdmap), [], [], 30)
                if not r:
                    break  # sin eventos 30 s: re-enumerar teclados (hotplug)
                for fd in r:
                    for e in fdmap[fd].read():
                        if e.type != ecodes.EV_KEY:
                            continue
                        if e.code in (ecodes.KEY_LEFTMETA, ecodes.KEY_RIGHTMETA):
                            meta[fd] = (e.value != 0)
                        elif e.code == ecodes.KEY_P and e.value == 1 and meta.get(fd):
                            now = time.time()
                            if now - last > 0.6:
                                last = now
                                print("Win+P -> mostrar/ocultar clima", flush=True)
                                _r = subprocess.run(["bash", TOGGLE], capture_output=True, text=True, timeout=20)
                                print(f"Win+P -> toggle.sh exit={_r.returncode} err={_r.stderr.strip()[:160]!r}", flush=True)
        except Exception as ex:
            print(f"Win+P: reiniciando escucha ({ex})", flush=True)
            time.sleep(3)

if __name__ == "__main__":
    main()
