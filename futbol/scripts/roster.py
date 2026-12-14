#!/usr/bin/env python3
"""Plantillas completas de los dos equipos (ESPN roster).

Uso:
    python3 roster.py <slug> <home_id> <away_id> <home_name> <away_name>

Devuelve por equipo la lista de jugadores con dorsal, nombre, posición y edad.
"""
import json
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

HEADERS = {
    "User-Agent": ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
                   "(KHTML, like Gecko) Chrome/124.0 Safari/537.36"),
    "Accept": "application/json",
}

POS_ES = {
    "G": "Arquero", "GK": "Arquero",
    "D": "Defensor", "DF": "Defensor",
    "M": "Mediocampista", "MF": "Mediocampista",
    "F": "Delantero", "FW": "Delantero", "S": "Delantero",
}
POS_EN = {
    "Goalkeeper": "Arquero", "Keeper": "Arquero",
    "Defender": "Defensor", "Midfielder": "Mediocampista",
    "Forward": "Delantero", "Attacker": "Delantero", "Striker": "Delantero",
}
POS_ALIAS = {
    "Arquero": "Arquero", "Portero": "Arquero", "Guardameta": "Arquero",
    "Defensor": "Defensor", "Defensa": "Defensor",
    "Mediocampista": "Mediocampista", "Centrocampista": "Mediocampista", "Volante": "Mediocampista",
    "Delantero": "Delantero", "Atacante": "Delantero", "Extremo": "Delantero",
}
POS_ORDER = {"Arquero": 0, "Defensor": 1, "Mediocampista": 2, "Delantero": 3}


def get_json(url):
    req = urllib.request.Request(url, headers=HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=12) as r:
            return json.loads(r.read().decode("utf-8", "replace"))
    except Exception:
        return None


def fetch_roster(slug, team_id, team_name):
    if not team_id:
        return {"name": team_name, "players": []}
    url = ("https://site.api.espn.com/apis/site/v2/sports/soccer/%s/teams/%s/roster"
           "?region=pe&lang=es" % (urllib.parse.quote(str(slug)), urllib.parse.quote(str(team_id))))
    d = get_json(url) or {}
    athletes = d.get("athletes") or []
    team = d.get("team") or {}
    players = []
    for p in athletes:
        pos_info = p.get("position") or {}
        pos_abbr = (pos_info.get("abbreviation") or "").upper()
        pos = POS_EN.get(pos_info.get("name") or "")
        if not pos:
            pos = POS_ALIAS.get(pos_info.get("displayName") or "")
        if not pos:
            pos = POS_ES.get(pos_abbr, "Otro")
        num = p.get("jersey")
        if num is None:
            num = p.get("jerseyNumber")
        players.append({
            "num": "" if num is None else str(num),
            "name": p.get("displayName") or p.get("fullName") or "",
            "pos": pos,
            "posAbbr": pos_abbr,
            "age": p.get("age") or "",
        })
    players = [x for x in players if x["name"]]
    players.sort(key=lambda x: (
        POS_ORDER.get(x["pos"], 9),
        999 if x["num"] == "" else int(x["num"]) if x["num"].isdigit() else 998,
        x["name"],
    ))
    return {
        "name": team.get("displayName") or team_name,
        "players": players,
    }


def main():
    args = sys.argv[1:]
    if len(args) < 5:
        print(json.dumps({"ok": False, "error": "faltan argumentos"}, ensure_ascii=False))
        return
    slug, home_id, away_id, home_name, away_name = args[:5]
    with ThreadPoolExecutor(max_workers=2) as ex:
        fh = ex.submit(fetch_roster, slug, home_id, home_name)
        fa = ex.submit(fetch_roster, slug, away_id, away_name)
        home = fh.result()
        away = fa.result()
    print(json.dumps({"ok": True, "home": home, "away": away}, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
