#!/usr/bin/env python3
"""Todos los equipos: clubes de las ligas del panel + selecciones por
confederación (CONMEBOL, UEFA, CONCACAF, AFC, CAF, OFC).

Uso: teams.py   (sin argumentos)
Salida: {"ok":true,
  "clubes":[{"league":..., "slug":..., "teams":[T,...]}, ...],
  "paises":[{"confed":"CONMEBOL", "slug":..., "teams":[T,...]}, ...]}
T = {id, name, short, abbr, location, nickname, color, alternateColor, logo}
Los clubes se deduplican por id (uno que juega su liga y la Champions
aparece una sola vez, en la primera competición en este orden).
"""

import sys
import json
import urllib.request
import urllib.parse
from concurrent.futures import ThreadPoolExecutor

UA = {
    "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
                  "(KHTML, like Gecko) Chrome/126.0 Safari/537.36",
    "Accept": "application/json",
    "Accept-Language": "es-PE,es;q=0.9",
}

CLUB_LEAGUES = [
    ("eng.1", "Premier League"),
    ("esp.1", "LaLiga"),
    ("ita.1", "Serie A"),
    ("ger.1", "Bundesliga"),
    ("fra.1", "Ligue 1"),
    ("per.1", "Liga 1 Perú"),
    ("uefa.champions", "Champions League"),
    ("uefa.europa", "Europa League"),
    ("fifa.cwc", "Mundial de Clubes"),
]

CONFEDS = [
    ("CONMEBOL", "fifa.worldq.conmebol"),
    ("UEFA", "fifa.worldq.uefa"),
    ("CONCACAF", "fifa.worldq.concacaf"),
    ("AFC", "fifa.worldq.afc"),
    ("CAF", "fifa.worldq.caf"),
    ("OFC", "fifa.worldq.ofc"),
]


def get(url, timeout=16):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8", "replace"))


def dark_logo(team):
    logos = team.get("logos") or []
    for lo in logos:
        if "dark" in (lo.get("rel") or []):
            return lo.get("href") or ""
    return (logos[0].get("href") if logos else "") or team.get("logo") or ""


def parse_entry(entry, slug):
    t = entry.get("team") or entry
    return {
        "id": str(t.get("id") or ""),
        "name": t.get("displayName") or t.get("name") or "",
        "short": t.get("shortDisplayName") or t.get("name") or "",
        "abbr": t.get("abbreviation") or "",
        "location": t.get("location") or "",
        "nickname": t.get("nickname") or "",
        "slug": slug,
        "color": t.get("color") or "",
        "alternateColor": t.get("alternateColor") or "",
        "logo": dark_logo(t),
    }


def fetch_league(item):
    slug, label = item
    url = ("https://site.api.espn.com/apis/site/v2/sports/soccer/%s/teams"
           "?region=pe&lang=es" % urllib.parse.quote(slug))
    try:
        d = get(url)
        teams = (((d.get("sports") or [{}])[0].get("leagues") or [{}])[0].get("teams") or [])
        out = [parse_entry(e, slug) for e in teams]
        out = [t for t in out if t["id"] and t["name"]]
        out.sort(key=lambda t: t["name"].lower())
        return label, slug, out
    except Exception:
        return label, slug, []


def main():
    clubes = []
    seen = set()
    with ThreadPoolExecutor(max_workers=8) as ex:
        results = list(ex.map(fetch_league, CLUB_LEAGUES))
    for label, slug, teams in results:
        fresh = []
        for t in teams:
            if t["id"] in seen:
                continue
            seen.add(t["id"])
            t = dict(t)
            t["league"] = label
            fresh.append(t)
        if fresh:
            clubes.append({"league": label, "slug": slug, "teams": fresh})

    paises = []
    with ThreadPoolExecutor(max_workers=6) as ex:
        results = list(ex.map(fetch_league, [(s, c) for c, s in CONFEDS]))
    by_slug = {slug: teams for _label, slug, teams in results}
    for confed, slug in CONFEDS:
        teams = by_slug.get(slug) or []
        for t in teams:
            t["league"] = confed
        if teams:
            paises.append({"confed": confed, "slug": slug, "teams": teams})

    print(json.dumps({
        "ok": True,
        "clubes": clubes,
        "paises": paises,
        "clubCount": sum(len(g["teams"]) for g in clubes),
        "countryCount": sum(len(g["teams"]) for g in paises),
    }, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
