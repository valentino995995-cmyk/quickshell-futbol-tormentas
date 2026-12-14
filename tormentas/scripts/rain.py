#!/usr/bin/env python3
"""Chequeo EN VIVO de lluvia actual (Open-Meteo, solo 'current'). Una línea JSON.
Uso: rain.py lat lon
"""
import json, sys, urllib.request

lat = sys.argv[1] if len(sys.argv) > 1 else "-4.9038939"
lon = sys.argv[2] if len(sys.argv) > 2 else "-80.6852794"
u = ("https://api.open-meteo.com/v1/forecast?"
     f"latitude={lat}&longitude={lon}"
     "&current=temperature_2m,precipitation,weather_code,wind_speed_10m,wind_gusts_10m"
     "&forecast_days=1&timezone=America%2FLima")
req = urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0 detector-tormentas/1.0"})
with urllib.request.urlopen(req, timeout=15) as r:
    d = json.load(r)
c = d.get("current", {})
print(json.dumps({"code": c.get("weather_code"), "curPrec": c.get("precipitation") or 0,
                  "temp": c.get("temperature_2m"), "wind": c.get("wind_speed_10m"),
                  "gust": c.get("wind_gusts_10m"), "time": c.get("time")},
                 ensure_ascii=False, separators=(",", ":")))
