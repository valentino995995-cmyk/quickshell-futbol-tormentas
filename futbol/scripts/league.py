#!/usr/bin/env python3
"""Calendario completo de una competición hasta el fin de la temporada.

Uso: league.py <slug> <comp365> <nombreLiga>

Con comp365 (>0) pagina los partidos de 365Scores hacia adelante
(current + aftergame/direction=1) hasta que cambia la temporada o se
agotan las páginas. Sin comp365 recorre día a día el scoreboard de ESPN
de los próximos 210 días.

Salida: {"ok": true, "league":..., "slug":..., "source":"365|espn",
         "seasonNum":..., "count":N, "endDate":ISO,
         "rounds":[{"round":N,"label":"Fecha 20","matches":[M,...]},...]}
Cada M tiene la misma forma que los partidos del panel (id, slug, league,
date, state, home/away con logo, homeScore/awayScore, game365id, round).
Para 365 el id es "365:<id365>" porque no hay id de ESPN a la mano; el
detalle (detail.py) lo reconoce y trabaja solo con 365Scores.
"""

import sys
import os
import json
import re
import datetime
import urllib.request
import urllib.parse
from concurrent.futures import ThreadPoolExecutor

UA = {
    "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
                  "(KHTML, like Gecko) Chrome/126.0 Safari/537.36",
    "Referer": "https://www.365scores.com/",
    "Accept": "application/json, text/plain, */*",
    "Accept-Language": "es-PE,es;q=0.9",
}


def get(url, timeout=16):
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


def score_str(v):
    if v is None or v == "":
        return ""
    if v == -1 or v == -1.0 or str(v) in ("-1", "-1.0"):
        return ""
    try:
        return str(int(v))
    except Exception:
        return str(v)


def parse_dt(s):
    try:
        return datetime.datetime.fromisoformat((s or "").replace("Z", "+00:00"))
    except Exception:
        return None


def team365(c):
    return {
        "id": str(c.get("id") or ""),
        "name": c.get("name") or c.get("longName") or "",
        "short": c.get("shortName") or c.get("name") or "",
        "abbr": c.get("symbolicName") or "",
        "logo": logo_url(c),
    }


def fetch_365(comp):
    """Devuelve (games, seasonNum) de la temporada actual hacia adelante."""
    base = ("https://webws.365scores.com/web/games/current/?competitions=%s"
            "&appTypeId=5&langId=14&timezoneName=America%%2FLima&userCountryId=112" % comp)
    games = {}
    order = []
    season = None

    def add(g):
        gid = g.get("id")
        if gid and gid not in games:
            games[gid] = g
            order.append(gid)
            return True
        return False

    first = get(base)
    page = first.get("games") or []
    for g in page:
        add(g)
        if season is None and g.get("seasonNum") is not None:
            season = g.get("seasonNum")

    # paginar hacia adelante con aftergame/direction=1
    now = datetime.datetime.now(datetime.timezone.utc)
    limit_dt = now + datetime.timedelta(days=400)
    after = page[-1].get("id") if page else None
    for _ in range(30):
        if not after:
            break
        url = ("https://webws.365scores.com/web/games/?langId=14&timezoneId=74"
               "&userCountryId=112&apptype=5&competitions=%s&games=1"
               "&aftergame=%s&direction=1" % (comp, after))
        try:
            d = get(url)
        except Exception:
            break
        gg = d.get("games") or []
        if not gg:
            break
        added = 0
        for g in gg:
            if add(g):
                added += 1
        if added == 0:
            break
        # siguiente cursor: el que trae nextPage o el último de la página
        nxt = ((d.get("paging") or {}).get("nextPage") or "")
        m = re.search(r"aftergame=(\d+)", nxt)
        after = m.group(1) if m else str(gg[-1].get("id") or "")
        # corta si toda la página ya es de otra temporada
        if season is not None and all((g.get("seasonNum") != season) for g in gg):
            break
        dates = [parse_dt(g.get("startTime")) for g in gg]
        dates = [x for x in dates if x]
        if dates and min(dates) > limit_dt:
            break

    out = [games[gid] for gid in order]
    if season is not None:
        out = [g for g in out if g.get("seasonNum") in (None, season)]
    return out, season


def to_match365(g, slug, league_name):
    start = g.get("startTime") or ""
    grp = g.get("statusGroup")
    if grp == 4 or "final" in (g.get("statusText") or "").lower():
        state = "post"
    elif grp == 3:
        state = "in"
    else:
        state = "pre"
    rnd = g.get("roundNum")
    rname = (g.get("roundName") or "").strip()
    if rnd:
        label = ("%s %s" % (rname, rnd)).strip() if rname else "Fecha %s" % rnd
        rnum = int(rnd)
    elif rname:
        label = rname
        rnum = 0
    else:
        label = g.get("competitionDisplayName") or league_name
        rnum = 0
    return {
        "id": "365:" + str(g.get("id") or ""),
        "game365id": str(g.get("id") or ""),
        "slug": slug,
        "league": league_name,
        "group": "clubes",
        "date": start,
        "state": state,
        "detail": g.get("shortStatusText") or g.get("statusText") or "",
        "clock": g.get("gameTimeDisplay") or "",
        "home": team365(g.get("homeCompetitor") or {}),
        "away": team365(g.get("awayCompetitor") or {}),
        "homeScore": score_str((g.get("homeCompetitor") or {}).get("score")),
        "awayScore": score_str((g.get("awayCompetitor") or {}).get("score")),
        "isPeru": False,
        "round": rnum,
        "roundLabel": label,
        "stage": g.get("stageNum") or 0,
    }


# ── respaldo ESPN día a día (competiciones sin id en 365) ────────────────────

def _espn_team(c):
    t = c.get("team") or {}
    logos = t.get("logos") or []
    logo = ""
    for lo in logos:
        if "dark" in (lo.get("rel") or []):
            logo = lo.get("href") or ""
            break
    if not logo:
        logo = t.get("logo") or (logos[0].get("href") if logos else "") or ""
    return {
        "id": str(t.get("id") or ""),
        "name": t.get("displayName") or t.get("name") or "",
        "short": t.get("shortDisplayName") or t.get("abbreviation") or t.get("displayName") or "",
        "abbr": t.get("abbreviation") or "",
        "logo": logo,
    }


def _espn_day(args):
    slug, day = args
    url = ("https://site.api.espn.com/apis/site/v2/sports/soccer/%s/scoreboard?dates=%s"
           % (urllib.parse.quote(slug), day.strftime("%Y%m%d")))
    try:
        return day, get(url, timeout=12).get("events") or []
    except Exception:
        return day, []


def fetch_espn(slug, league_name):
    now = datetime.datetime.now(datetime.timezone.utc)
    start_day = now.date()
    days = [start_day + datetime.timedelta(days=i) for i in range(211)]
    out = []
    with ThreadPoolExecutor(max_workers=24) as ex:
        for day, events in ex.map(_espn_day, [(slug, d) for d in days]):
            for ev in events:
                comp = (ev.get("competitions") or [{}])[0]
                comps = comp.get("competitors") or []
                home = next((c for c in comps if c.get("homeAway") == "home"), None)
                away = next((c for c in comps if c.get("homeAway") == "away"), None)
                if not home or not away:
                    continue
                st = ((ev.get("status") or {}).get("type") or {})
                state = st.get("state") if st.get("state") in ("in", "post") else "pre"
                when = parse_dt(ev.get("date") or "")
                if when and when < now - datetime.timedelta(hours=3):
                    continue
                out.append({
                    "id": str(ev.get("id") or ""),
                    "game365id": "",
                    "slug": slug,
                    "league": league_name,
                    "group": "selecciones",
                    "date": ev.get("date") or "",
                    "state": state,
                    "detail": st.get("shortDetail") or st.get("detail") or "",
                    "clock": "",
                    "home": _espn_team(home),
                    "away": _espn_team(away),
                    "homeScore": score_str(home.get("score")),
                    "awayScore": score_str(away.get("score")),
                    "isPeru": False,
                    "round": 0,
                    "roundLabel": "",
                    "stage": 0,
                })
    out.sort(key=lambda m: m["date"])
    return out


MESES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
DIAS = ["lun", "mar", "mié", "jue", "vie", "sáb", "dom"]


def day_label(iso):
    d = parse_dt(iso)
    if not d:
        return iso[:10]
    return "%s %d %s" % (DIAS[d.weekday()], d.day, MESES[d.month - 1])


def group_rounds(matches, group_of):
    rounds = []
    index = {}
    for m in matches:
        key, label, rnum = group_of(m)
        if key not in index:
            index[key] = len(rounds)
            rounds.append({"round": rnum, "label": label, "matches": []})
        rounds[index[key]]["matches"].append(m)
    rounds.sort(key=lambda r: (r["matches"][0]["date"] if r["matches"] else ""))
    return rounds


# Imagen oficial verificada por competición (prioridad sobre Commons).
# Champions: og:image de la página oficial de la UEFA (fixtures-results).
PHOTO_PREFERRED = {
    "uefa.champions": (
        "https://img.uefa.com/imgml/uefacom/ucl/social/og-matches.jpg",
        "https://www.uefa.com/uefachampionsleague/fixtures-results/",
    ),
}

PHOTO_QUERIES = {
    "uefa.champions": "UEFA Champions League Final stadium",
    "uefa.europa": "UEFA Europa League stadium final",
    "eng.1": "Emirates Stadium Premier League match",
    "esp.1": "LaLiga football stadium Spain",
    "ita.1": "Serie A stadium Italy football crowd",
    "ger.1": "Bundesliga stadium crowd fans",
    "fra.1": "Ligue 1 stadium France football",
    "per.1": "Estadio Nacional Lima Peru",
    "fifa.worldq.conmebol": "South America football stadium World Cup qualifier",
    "fifa.worldq.uefa": "UEFA football stadium crowd Europe",
    "uefa.nations": "UEFA Nations League stadium",
    "fifa.friendly": "international football friendly stadium",
    "conmebol.america": "Copa America stadium final",
    "fifa.world": "FIFA World Cup stadium final",
    "fifa.cwc": "Club World Cup stadium football",
}


def _wiki_get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "FutbolQuickshell/1.0 (widget personal de Quickshell)"})
    with urllib.request.urlopen(req, timeout=14) as r:
        return json.loads(r.read().decode("utf-8", "replace"))


def comp_logo(slug):
    try:
        today = datetime.date.today().strftime("%Y%m%d")
        d = get("https://site.api.espn.com/apis/site/v2/sports/soccer/%s/scoreboard?dates=%s"
                % (urllib.parse.quote(slug), today))
        lg = (d.get("leagues") or [{}])[0]
        logos = lg.get("logos") or []
        for lo in logos:
            if "dark" in (lo.get("rel") or []):
                return lo.get("href") or ""
        return (logos[0].get("href") if logos else "") or ""
    except Exception:
        return ""


def _photo_score(title):
    t = (title or "").lower()
    score = 0
    if "stadium" in t or "estadio" in t:
        score += 4
    if "final" in t:
        score += 2
    if "trophy" in t or "trofeo" in t:
        score += 2
    if "pitch" in t or "aerial" in t:
        score += 1
    if "crowd" in t:
        score += 1
    # nada de gente en bus de fiesta, desfiles ni plazas decoradas
    for bad in ("bus", "parade", "plaza", "street", "decoration", "posing",
                "mural", "fans posing", "open-top", "open top"):
        if bad in t:
            score -= 6
    return score


def comp_photo(slug, league_name):
    pref = PHOTO_PREFERRED.get(slug)
    if pref:
        # descargar a caché: el CDN de la UEFA no siempre carga en QML
        url, source = pref
        try:
            cache = os.path.join(os.path.expanduser("~"), ".cache", "quickshell",
                                   "by-shell", "futbol", "comp")
            os.makedirs(cache, exist_ok=True)
            dest = os.path.join(cache, re.sub(r"[^A-Za-z0-9_.-]+", "_", slug) + ".jpg")
            if not (os.path.isfile(dest) and os.path.getsize(dest) > 10000):
                import subprocess
                r = subprocess.run(["curl", "-sL", "--max-time", "25", "-o", dest, url],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=35)
                if r.returncode != 0 or not (os.path.isfile(dest) and os.path.getsize(dest) > 10000):
                    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
                    with urllib.request.urlopen(req, timeout=25) as resp, open(dest, "wb") as f:
                        f.write(resp.read())
            if os.path.isfile(dest) and os.path.getsize(dest) > 10000:
                return {"url": "file://" + dest, "source": source}
        except Exception:
            pass
        return {"url": url, "source": source}
    queries = [PHOTO_QUERIES.get(slug, ""), "%s football stadium crowd" % league_name]
    best = None
    for q in queries:
        if not q:
            continue
        try:
            u = ("https://commons.wikimedia.org/w/api.php?action=query&generator=search"
                 "&gsrsearch=%s&gsrnamespace=6&gsrlimit=8&prop=imageinfo&iiprop=url|size"
                 "&iiurlwidth=1280&format=json" % urllib.parse.quote(q))
            d = _wiki_get(u)
            pages = (((d.get("query") or {}).get("pages") or {}).values())
            for p in pages:
                ii = (p.get("imageinfo") or [{}])[0]
                url = ii.get("thumburl") or ii.get("url") or ""
                clean = url.lower().split("?")[0]
                title_l = (p.get("title") or "").lower()
                if ".pdf" in clean or title_l.endswith((".pdf", ".djvu", ".webm", ".svg")):
                    continue
                if "location_map" in clean:
                    continue
                if not clean.endswith((".jpg", ".jpeg", ".png")):
                    continue
                sc = _photo_score(p.get("title") or "")
                if best is None or sc > best[0]:
                    best = (sc, {"url": url, "source": ii.get("descriptionurl") or ""})
        except Exception:
            continue
    if best and best[0] >= 0:
        return best[1]
    return {"url": "", "source": ""}


def main():
    args = sys.argv[1:]
    if len(args) < 3:
        print(json.dumps({"ok": False, "error": "faltan argumentos"}))
        return
    slug, comp_raw, league_name = args[:3]
    try:
        comp = int(comp_raw)
    except Exception:
        comp = 0

    matches = []
    source = "espn"
    season = None
    error = ""
    if comp > 0:
        try:
            games, season = fetch_365(comp)
            now = datetime.datetime.now(datetime.timezone.utc)
            cutoff = now - datetime.timedelta(hours=12)
            for g in games:
                dt = parse_dt(g.get("startTime") or "")
                if dt and dt < cutoff:
                    continue
                matches.append(to_match365(g, slug, league_name))
            source = "365"
        except Exception as e:
            error = str(e)
            matches = []
    if not matches:
        try:
            matches = fetch_espn(slug, league_name)
            source = "espn"
            if comp > 0:
                error = error or "sin datos en 365"
        except Exception as e:
            print(json.dumps({"ok": False, "error": str(e) or error}))
            return

    matches.sort(key=lambda m: m["date"] or "")

    def key365(m):
        label = m.get("roundLabel") or ""
        if m.get("round"):
            return (("r%s-s%s" % (m["round"], m.get("stage") or 0)), label, m["round"])
        return (("d" + (m["date"] or "")[:10]), day_label(m["date"]), 0)

    rounds = group_rounds(matches, key365)
    end_date = matches[-1]["date"] if matches else ""
    theme = {"logo": "", "photo": "", "photoSource": ""}
    try:
        with ThreadPoolExecutor(max_workers=2) as ex:
            f_logo = ex.submit(comp_logo, slug)
            f_photo = ex.submit(comp_photo, slug, league_name)
            theme["logo"] = f_logo.result()
            ph = f_photo.result()
            theme["photo"] = ph.get("url") or ""
            theme["photoSource"] = ph.get("source") or ""
    except Exception:
        pass
    print(json.dumps({
        "ok": True,
        "league": league_name,
        "slug": slug,
        "theme": theme,
        "source": source,
        "seasonNum": season,
        "count": len(matches),
        "endDate": end_date,
        "rounds": rounds,
    }, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
