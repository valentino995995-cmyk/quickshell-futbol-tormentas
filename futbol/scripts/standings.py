#!/usr/bin/env python3
"""Tablas de posiciones de 365Scores con forma reciente.

Salida:
  {"ok": true, "standings": {"7": {"name": "...", "rows": [...]}, ...}}
Cada fila: position, name, abbr, logo, pj, g, e, p, gf, ga, dg, pts, form[]
donde form usa 1=victoria, 2=empate, 0=derrota (igual que 365Scores).
"""

import json
import urllib.request
from concurrent.futures import ThreadPoolExecutor

UA = {
    "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
                  "(KHTML, like Gecko) Chrome/126.0 Safari/537.36",
    "Referer": "https://www.365scores.com/",
    "Accept": "application/json, text/plain, */*",
    "Accept-Language": "es-PE,es;q=0.9",
}

COMPS = {
    572: "Champions League",
    7: "Premier League",
    11: "LaLiga",
    17: "Serie A",
    25: "Bundesliga",
    35: "Ligue 1",
    573: "Europa League",
    583: "Liga 1 Perú",
}

BASE = ("https://webws.365scores.com/web/standings/?competitions=%s&appTypeId=5"
        "&langId=1&timezoneName=America%%2FLima&userCountryId=112")


def get(url, timeout=14):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8", "replace"))


def logo_url(team):
    tid = team.get("id")
    if not tid:
        return ""
    ver = team.get("imageVersion") or 1
    return ("https://imagecache.365scores.com/image/upload/f_png,w_48,h_48,"
            "c_limit,q_auto:eco,dpr_2/v1/Competitors/%s?imageVersion=%s" % (tid, ver))


def form_for(row):
    team_id = (row.get("competitor") or {}).get("id")
    form = []
    for g in (row.get("detailedRecentForm") or []):
        h = g.get("homeCompetitor") or {}
        a = g.get("awayCompetitor") or {}
        outcome = None
        if h.get("id") == team_id:
            outcome = h.get("outcome")
        elif a.get("id") == team_id:
            outcome = a.get("outcome")
        if outcome in (0, 1, 2):
            form.append(int(outcome))
    # 365 entrega lo más reciente primero; se muestra de viejo a nuevo
    return list(reversed(form[:5]))


def parse(comp_id, payload):
    blocks = payload.get("standings") or []
    if not blocks:
        return None
    block = None
    for b in blocks:
        if b.get("rows"):
            block = b
            if b.get("isCurrentStage"):
                break
    if not block:
        return None
    rows = []
    for r in (block.get("rows") or []):
        team = r.get("competitor") or {}
        gf = r.get("for") or 0
        ga = r.get("against") or 0
        rows.append({
            "position": r.get("position") or 0,
            "name": team.get("name") or "",
            "abbr": team.get("symbolicName") or "",
            "logo": logo_url(team),
            "pj": r.get("gamePlayed") or 0,
            "g": r.get("gamesWon") or 0,
            "e": r.get("gamesEven") or 0,
            "p": r.get("gamesLost") or 0,
            "gf": gf,
            "ga": ga,
            "dg": int(gf) - int(ga),
            "pts": int(r.get("points") or 0),
            "form": form_for(r),
        })
    rows.sort(key=lambda x: (x["position"] or 999))
    return {"name": block.get("displayName") or COMPS.get(comp_id, ""), "rows": rows}


def main():
    out = {"ok": True, "standings": {}, "errors": []}

    def safe(item):
        cid, name = item
        try:
            return cid, parse(cid, get(BASE % cid))
        except Exception as e:
            return cid, {"error": str(e)}

    with ThreadPoolExecutor(max_workers=7) as ex:
        for cid, res in ex.map(safe, COMPS.items()):
            if not res:
                out["errors"].append("%s: sin datos" % COMPS[cid])
            elif "error" in res:
                out["errors"].append("%s: %s" % (COMPS[cid], res["error"]))
            else:
                out["standings"][str(cid)] = res

    if not out["standings"]:
        out["ok"] = False
        out["error"] = "no se pudo cargar ninguna tabla"
    print(json.dumps(out, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
