#!/usr/bin/env python3
"""Detector de tormentas/lluvias intensas: Open-Meteo + avisos SENAMHI (Río Chira/Piura) + sismos USGS M6+.
Imprime UNA línea JSON para Quickshell y guarda caché (para mostrar al instante al abrir).
Optimizado: descargas en paralelo y timeouts cortos. Solo stdlib.
"""
import json, re, sys, html, math, urllib.request, urllib.parse, os
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone, timedelta

UA = {"User-Agent": "Mozilla/5.0 detector-tormentas/1.0"}
SENAMHI = "https://www.senamhi.gob.pe/"
CACHE = os.path.expanduser("~/.local/state/tormentas/cache.json")

def get(url, timeout=12):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", "ignore")

def norm(s):
    import unicodedata
    return "".join(c for c in unicodedata.normalize("NFD", (s or "").upper())
                   if unicodedata.category(c) != "Mn")

def locate(errors):
    try:
        j = json.loads(get("https://ipwho.is/", 4))
        if j.get("success"):
            return float(j["latitude"]), float(j["longitude"]), f'{j.get("city","")}, {j.get("region","")}', norm(j.get("region", "PIURA"))
    except Exception as e:
        errors.append(f"ipwho.is: {e}")
    return -4.9038939, -80.6852794, "Sullana, Piura (aprox.)", "PIURA"

def group_key(title, inicio):
    """Mismo episodio = mismo río + misma estación + misma fecha de inicio,
    aunque cambien el N° de aviso (ca) y el nivel (AMARILLO->NARANJA->ROJO)."""
    t = norm(title)
    m = re.search(r"ESTACION\s+(.+)$", t)
    station = m.group(1).strip() if m else t[:60]
    r = re.search(r"RIO\s+([A-ZÑ]+)", t)
    river = r.group(1) if r else ""
    return f"{river}@{station}@{inicio}"

def senamhi_events(page):
    h = get(SENAMHI + "?p=" + page)
    out = []
    for tr in re.findall(r"<tr[^>]*>(.*?)</tr>", h, re.S | re.I):
        tds = re.findall(r"<td[^>]*>(.*?)</td>", tr, re.S | re.I)
        if len(tds) < 3:
            continue
        cells = [html.unescape(re.sub(r"<[^>]+>", " ", c)).replace("\xa0", " ") for c in tds]
        cells = [re.sub(r"\s+", " ", c).strip() for c in cells]
        m = re.search(r'href="([^"]+)"', tr, re.I)
        href = html.unescape(m.group(1)) if m else ""
        if href.startswith("./"):
            href = SENAMHI.rstrip("/") + "/" + href[2:]
        nivel = cells[-1].upper()
        if nivel not in ("AMARILLO", "NARANJA", "ROJO"):
            continue
        dates = re.findall(r"\d{4}-\d{2}-\d{2}", " ".join(cells))
        ca = (re.search(r"[?&]ca=([^&]+)", href) or [None, ""])[1]
        nro = re.sub(r"\D", "", cells[1]) if len(cells) > 1 else ""
        out.append({
            "vigente": "(vigente)" in cells[1].lower() if len(cells) > 1 else False,
            "title": cells[0], "nro": nro, "nivel": nivel,
            "inicio": dates[0] if dates else "", "fin": dates[1] if len(dates) > 1 else "",
            "url": href,
            "id": f"senamhi-{ca or norm(cells[0])[:40]}-{nro}-{nivel}",
            "group": group_key(cells[0], dates[0] if dates else ""),
        })
    return out

KEYS_BY_DEPT = ["CHIRA", "PIURA", "SULLANA", "TUMBES", "LANCONES", "LA ARDILLA",
                "SIMON RODRIGUEZ", "TAMBOGRANDE", "QUERECOTILLO", "MARCAVELICA",
                "RIO BIGOTE", "RIO ALAMOR"]

def relevant(e, dept):
    t = norm(e["title"])
    keys = list(KEYS_BY_DEPT)
    if dept and dept not in keys:
        keys.append(dept)
    if any(k in t for k in keys):
        return True
    return bool(re.search(r"LLUVIA|TORMENTA|DESBORDE|CRECIDA|QUEBRADA|EL NINO", t)) and dept == "PIURA"

def fetch_weather(lat, lon, errors):
    try:
        u = ("https://api.open-meteo.com/v1/forecast?"
             f"latitude={lat}&longitude={lon}"
             "&current=temperature_2m,precipitation,weather_code,wind_speed_10m,wind_gusts_10m"
             "&hourly=temperature_2m,precipitation_probability,precipitation,cape,weather_code,wind_gusts_10m"
             "&forecast_days=4&timezone=America%2FLima")
        d = json.loads(get(u, 12))
        h = d["hourly"]; now = datetime.now(timezone.utc).timestamp()
        idx = min(range(len(h["time"])), key=lambda i: abs(datetime.fromisoformat(h["time"][i]).timestamp() - now))
        sl = lambda k, n: [v for v in (h[k][idx:idx+n] or []) if v is not None]
        cape = max(sl("cape", 4) or [0]); pp = max(sl("precipitation_probability", 3) or [0])
        prec = max(sl("precipitation", 3) or [0]); gust = max(sl("wind_gusts_10m", 3) or [0])
        codes = h["weather_code"][idx:idx+4]
        s = 50 if cape >= 2500 else 42 if cape >= 1500 else 32 if cape >= 800 else 20 if cape >= 400 else 10 if cape >= 100 else 0
        s += min(20, pp * 0.2) + min(15, prec * 4)
        if 99 in codes: s += 28
        elif 96 in codes: s += 26
        elif 95 in codes: s += 20
        elif any(c in codes for c in (80, 81, 82, 65, 66, 67, 85, 86)): s += 12
        elif any(c in codes for c in (51, 53, 55, 56, 57, 63, 64)): s += 6
        s += 15 if gust >= 75 else 10 if gust >= 60 else 5 if gust >= 40 else 0
        s = min(100, round(s))
        level = 0 if s < 10 else 1 if s < 30 else 2 if s < 50 else 3 if s < 70 else 4 if s < 85 else 5
        rain = lambda a, b: sum(v or 0 for v in h["precipitation"][a:b])
        return {
            "level": level, "score": s, "cape": cape, "pp": pp, "prec": prec, "gust": gust,
            "curPrec": d["current"].get("precipitation") or 0,
            "temp": d["current"]["temperature_2m"], "code": d["current"]["weather_code"],
            "wind": d["current"]["wind_speed_10m"],
            "rain24": round(rain(idx, idx+24), 1), "rain72": round(rain(idx, idx+72), 1),
            "peak24": round(max(h["precipitation"][idx:idx+24] or [0]), 1),
            "hourly": [{"t": h["time"][i][11:13], "cape": h["cape"][i] or 0,
                        "prec": h["precipitation"][i] or 0, "pp": h["precipitation_probability"][i] or 0}
                       for i in range(idx, min(idx+24, len(h["time"])))],
        }
    except Exception as e:
        errors.append(f"open-meteo: {e}")
        return {"level": 0, "score": 0, "cape": 0, "pp": 0, "prec": 0, "gust": 0, "curPrec": 0,
                "temp": None, "code": None, "wind": None, "rain24": 0, "rain72": 0, "peak24": 0, "hourly": []}

def fetch_usgs_raw(errors):
    now = datetime.now(timezone.utc)
    qs = urllib.parse.urlencode({"format": "geojson", "minmagnitude": 6,
        "starttime": (now - timedelta(days=7)).strftime("%Y-%m-%d"),
        "endtime": (now + timedelta(days=1)).strftime("%Y-%m-%d"), "orderby": "time-asc"})
    urls = ["https://earthquake.usgs.gov/fdsnws/event/1/query?" + qs,
            "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_day.geojson"]
    feats, seen = [], set()
    for u in urls:
        try:
            got = json.loads(get(u, 12)).get("features", [])
            for ft in got:
                if ft.get("id") not in seen:
                    seen.add(ft.get("id")); feats.append(ft)
            if got:
                break
        except Exception as ex:
            errors.append(f"usgs: {ex}")
    return feats

def main():
    errors = []
    result = {"errors": errors, "updated": datetime.now(timezone.utc).isoformat(), "events": [], "quakes": []}
    with ThreadPoolExecutor(max_workers=5) as ex:
        f_loc = ex.submit(locate, errors)
        f_hidro = ex.submit(senamhi_events, "avisos-hidrologicos")
        f_met = ex.submit(senamhi_events, "aviso-meteorologico")
        f_usgs = ex.submit(fetch_usgs_raw, errors)
        lat, lon, place, dept = f_loc.result()
        result.update({"lat": lat, "lon": lon, "place": place, "dept": dept})
        # clima (depende de la ubicación) mientras tanto SENAMHI/USGS ya vienen en paralelo
        result.update(fetch_weather(lat, lon, errors))
        def _evs(fut, kind):
            try:
                evs = fut.result()
                if any(e.get("vigente") for e in evs):
                    evs = [e for e in evs if e.get("vigente")]
                for e in evs:
                    if relevant(e, dept):
                        e["kind"] = kind
                        result["events"].append(e)
            except Exception as ex2:
                errors.append(f"senamhi-{kind}: {ex2}")
        _evs(f_hidro, "hidro"); _evs(f_met, "met")
        try:
            feats = f_usgs.result()
        except Exception as e:
            feats = []; errors.append(f"usgs: {e}")
    result["events"] = result["events"][:10]
    # sismos M6.0+ cercanos a ti (solo >=6.0 activa)
    def hav(lat1, lon1, lat2, lon2):
        p1, p2 = math.radians(lat1), math.radians(lat2)
        dp, dl = math.radians(lat2-lat1), math.radians(lon2-lon1)
        a = math.sin(dp/2)**2 + math.cos(p1)*math.cos(p2)*math.sin(dl/2)**2
        return 2 * 6371 * math.asin(math.sqrt(a))
    for ft in feats:
        pr = ft.get("properties", {}); lo, la, dep = ft["geometry"]["coordinates"]
        mag = pr.get("mag") or 0
        if mag < 6.0:
            continue
        dist = hav(lat, lon, la, lo)
        if not ((-88 <= lo <= -65 and -22 <= la <= 3) or dist <= 2000):
            continue
        result["quakes"].append({"id": ft["id"], "mag": mag, "place": pr.get("place", ""),
            "time": pr.get("time"), "url": pr.get("url", ""), "lat": la, "lon": lo,
            "depth": round(dep), "dist": round(dist)})
    result["quakes"].sort(key=lambda x: x["time"] or 0, reverse=True)
    result["quakes"] = result["quakes"][:5]
    line = json.dumps(result, ensure_ascii=False, separators=(",", ":"))
    try:
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        with open(CACHE, "w", encoding="utf-8") as fh:
            fh.write(line)
    except Exception:
        pass
    print(line)

if __name__ == "__main__":
    main()
