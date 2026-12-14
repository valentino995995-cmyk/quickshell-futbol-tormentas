#!/usr/bin/env python3
"""Detalle de un partido: ESPN (estadísticas, alineaciones, goles) + 365Scores
(televisión para Perú, cuotas 1X2 y alineaciones de respaldo).

Uso:
  detail.py <slug> <eventId> <local> <visitante> <abbrLocal> <abbrVisitante> \
            <fechaISO> <estado> <nombreLiga> [game365]
"""

import sys
import json
import re
import unicodedata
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

LEAGUE_365 = {
    "uefa.champions": 572,
    "eng.1": 7,
    "esp.1": 11,
    "ita.1": 17,
    "ger.1": 25,
    "fra.1": 35,
    "uefa.europa": 573,
    "per.1": 583,
}

# Países que se consultan para juntar la televisión de cada región.
TV_COUNTRIES = [
    (112, "PER"), (10, "ARG"), (28, "CHI"), (109, "COL"), (31, "MEX"),
    (21, "BRA"), (111, "URU"), (113, "BOL"), (108, "PAR"), (110, "VEN"),
    (2, "ESP"), (18, "USA"), (166, "UK"),
]
TV_COUNTRY_NAME = dict(TV_COUNTRIES)

# Canales de referencia cuando 365Scores no tiene el dato (se muestran aparte).
TV_REF = {
    "uefa.champions": [
        "DAZN (España)", "TUDN (México)", "TV Azteca (México)",
        "ESPN / Disney+ (Sudamérica)", "TNT Sports (Brasil)", "Mega TV (Chile)",
    ],
    "uefa.europa": [
        "ESPN / Disney+ (Sudamérica)", "DSports", "TUDN (México)", "TNT Sports (Brasil)",
    ],
    "eng.1": [
        "ESPN / Disney+ (Sudamérica)", "DSports", "TNT Sports (Brasil)", "SKY Sports (México)",
    ],
    "esp.1": [
        "ESPN / Disney+ (Sudamérica)", "DSports", "SKY Sports (México)",
    ],
    "ita.1": ["ESPN / Disney+ (Sudamérica)", "DSports"],
    "ger.1": ["ESPN / Disney+ (Sudamérica)", "DSports"],
    "fra.1": ["ESPN / Disney+ (Sudamérica)", "DSports"],
    "per.1": ["L1 Max (Perú)", "Movistar Deportes (Perú)"],
}
TV_REF_SELECCIONES = ["DSports", "TNT Sports", "ESPN / Disney+ (Sudamérica)"]
TV_REF_PERU = ["América TV (Perú)", "Latina TV (Perú)", "Movistar Deportes (Perú)"]

STAT_ORDER = [
    ("possessionPct", "Posesión", True),
    ("totalShots", "Tiros", False),
    ("shotsOnTarget", "Tiros al arco", False),
    ("wonCorners", "Córners", False),
    ("foulsCommitted", "Faltas", False),
    ("yellowCards", "Amarillas", False),
    ("redCards", "Rojas", False),
    ("offsides", "Fueras de juego", False),
    ("saves", "Atajadas", False),
    ("totalPasses", "Pases", False),
    ("passPct", "Precisión de pase", True),
]


def get(url, timeout=14):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8", "replace"))


def norm(s):
    s = unicodedata.normalize("NFD", s or "")
    s = "".join(c for c in s if unicodedata.category(c) != "Mn")
    s = s.lower()
    s = re.sub(r"\[[^\]]*\]", " ", s)
    s = re.sub(r"\b(fc|cf|sc|ac|afc|club|de|the|cd|ud|rc|as|ss|ssc|calcio|football|futbol)\b", " ", s)
    s = re.sub(r"[^a-z0-9]+", " ", s)
    return " ".join(s.split())


def team_score(a_name, a_abbr, b):
    b_name = b.get("name") or b.get("longName") or ""
    b_abbr = b.get("symbolicName") or ""
    if a_abbr and b_abbr and a_abbr.upper() == b_abbr.upper():
        return 1.0
    na, nb = norm(a_name), norm(b_name)
    if not na or not nb:
        return 0.0
    if na == nb:
        return 1.0
    if na in nb or nb in na:
        return 0.9 if min(len(na), len(nb)) >= 4 else 0.6
    ta, tb = set(na.split()), set(nb.split())
    if ta and tb:
        inter = len(ta & tb)
        if inter / float(len(ta | tb)) >= 0.5:
            return 0.85
        if inter >= 1 and (len(ta) == 1 or len(tb) == 1):
            return 0.75
    return 0.0


def fnum(v):
    if v is None:
        return None
    try:
        return float(str(v).replace("%", "").replace(",", "."))
    except Exception:
        return None


def fmt(v, pct=False):
    n = fnum(v)
    if n is None:
        return "—"
    if pct:
        n = n * 100 if 0 <= n <= 1 else n
        return ("%.0f" % n) + "%"
    if abs(n - round(n)) < 0.05:
        return str(int(round(n)))
    return ("%.1f" % n)


def american_to_decimal(ml):
    try:
        ml = float(ml)
    except Exception:
        return None
    if ml == 0:
        return None
    return 1.0 + (ml / 100.0 if ml > 0 else 100.0 / abs(ml))


def probabilities(h, d, a):
    inv = []
    for x in (h, d, a):
        if not x or x <= 1:
            return None
        inv.append(1.0 / x)
    s = sum(inv)
    if s <= 0:
        return None
    p = [round(x / s * 100) for x in inv]
    diff = 100 - sum(p)
    p[p.index(max(p))] += diff
    return p


def parse_espn(data, home_abbr, away_abbr):
    out = {}
    header = data.get("header") or {}
    comps = header.get("competitions") or []
    comp = comps[0] if comps else {}
    competitors = comp.get("competitors") or []
    home = away = None
    for c in competitors:
        if c.get("homeAway") == "home":
            home = c
        elif c.get("homeAway") == "away":
            away = c
    if not home or not away:
        return None

    def side_team(c):
        t = c.get("team") or {}
        logos = t.get("logos") or []
        logo = ""
        for l in logos:
            if "dark" in (l.get("rel") or []):
                logo = l.get("href") or ""
                break
        if not logo:
            logo = t.get("logo") or (logos[0].get("href") if logos else "")
        return {
            "id": str(t.get("id") or ""),
            "name": t.get("displayName") or t.get("name") or "",
            "short": t.get("shortDisplayName") or t.get("name") or "",
            "abbr": t.get("abbreviation") or "",
            "logo": logo,
            "score": "" if c.get("score") is None else str(c.get("score")),
            "winner": bool(c.get("winner")),
        }

    out["home"] = side_team(home)
    out["away"] = side_team(away)
    status = (comp.get("status") or {}).get("type") or {}
    out["state"] = status.get("state") or "pre"
    out["detail"] = status.get("shortDetail") or status.get("detail") or ""
    out["clock"] = (comp.get("status") or {}).get("displayClock") or ""

    # ── estadísticas ──────────────────────────────────────────────
    stats = []
    box = (data.get("boxscore") or {}).get("teams") or []
    by_side = {}
    for t in box:
        side = t.get("homeAway")
        if side in ("home", "away"):
            by_side[side] = {s.get("name"): s.get("displayValue") for s in (t.get("statistics") or [])}
    if "home" in by_side and "away" in by_side:
        for key, label, is_pct in STAT_ORDER:
            hv, av = by_side["home"].get(key), by_side["away"].get(key)
            if hv is None and av is None:
                continue
            hn, an = fnum(hv), fnum(av)
            if is_pct and hn is not None and an is not None:
                if 0 <= hn <= 1 and 0 <= an <= 1:
                    hn, an = hn * 100, an * 100
            total = (hn or 0) + (an or 0)
            hp = round((hn or 0) / total * 100) if total > 0 else 50
            ap = 100 - hp if total > 0 else 50
            stats.append({
                "label": label,
                "home": fmt(hv, is_pct),
                "away": fmt(av, is_pct),
                "hp": hp,
                "ap": ap,
            })
    out["stats"] = stats

    # ── alineaciones ──────────────────────────────────────────────
    lineups = {}
    for r in (data.get("rosters") or []):
        t = r.get("team") or {}
        tid = str(t.get("id") or "")
        side = "home" if tid == out["home"]["id"] else ("away" if tid == out["away"]["id"] else None)
        if not side:
            continue
        roster = r.get("roster") or []
        starters, subs = [], []
        for p in roster:
            ath = p.get("athlete") or {}
            if not ath.get("displayName"):
                continue
            pos = p.get("position") or {}
            entry = {
                "num": str(p.get("jersey") or ""),
                "name": ath.get("displayName") or "",
                "pos": pos.get("displayName") or pos.get("abbreviation") or "",
                "posAbbr": pos.get("abbreviation") or "",
            }
            if p.get("starter"):
                starters.append(entry)
            elif p.get("active", True):
                subs.append(entry)
        lineups[side] = {
            "team": t.get("displayName") or "",
            "formation": r.get("formation") or "",
            "starters": starters,
            "subs": subs,
        }
    out["lineups"] = lineups

    # ── eventos (goles, tarjetas, cambios) ───────────────────────
    events = []
    for ev in (data.get("keyEvents") or []):
        typ = (ev.get("type") or {})
        tname = (typ.get("type") or "") + " " + (typ.get("text") or "")
        tname_l = tname.lower()
        if ev.get("scoringPlay") or typ.get("type") == "goal":
            if "disallow" in tname_l or "anulado" in tname_l:
                continue
            kind = "goal"
        elif "yellow" in tname_l or "amarilla" in tname_l:
            kind = "yellow"
        elif "red" in tname_l or "roja" in tname_l:
            kind = "red"
        elif "substitution" in tname_l or "sustitu" in tname_l or typ.get("type") == "substitution":
            kind = "sub"
        else:
            continue
        team = ev.get("team") or {}
        tid = str(team.get("id") or "")
        side = "home" if tid == out["home"]["id"] else ("away" if tid == out["away"]["id"] else "")
        parts = ev.get("participants") or []
        player = ""
        assist = ""
        if parts:
            player = (parts[0].get("athlete") or {}).get("displayName") or ""
        if len(parts) > 1 and kind == "goal":
            assist = (parts[1].get("athlete") or {}).get("displayName") or ""
        events.append({
            "id": str(ev.get("id") or ""),
            "type": kind,
            "clock": (ev.get("clock") or {}).get("displayValue") or "",
            "team": side,
            "teamName": team.get("displayName") or "",
            "player": player,
            "assist": assist,
            "text": ev.get("text") or ev.get("shortText") or "",
        })
    out["events"] = events

    # ── noticias relacionadas (ESPN, en español) ─────────────────
    news = []
    for a in ((data.get("news") or {}).get("articles") or []):
        imgs = a.get("images") or []
        img = ""
        for im in imgs:
            if im.get("url") and im.get("type") == "header":
                img = im["url"]
                break
        if not img:
            for im in imgs:
                if im.get("url"):
                    img = im["url"]
                    break
        web = ((a.get("links") or {}).get("web") or {}).get("href") or ""
        news.append({
            "id": str(a.get("id") or ""),
            "headline": a.get("headline") or "",
            "description": a.get("description") or "",
            "image": img,
            "published": a.get("published") or "",
            "source": a.get("source") or "ESPN",
            "link": web,
        })
        if len(news) >= 8:
            break
    out["news"] = news

    # ── sede / árbitros / TV ESPN ────────────────────────────────
    gi = data.get("gameInfo") or {}
    venue = gi.get("venue") or {}
    out["venue"] = venue.get("fullName") or ""
    out["attendance"] = gi.get("attendance") or ""
    tv = []
    for b in (data.get("broadcasts") or []):
        n = ((b.get("media") or {}).get("name") or b.get("media", {}).get("shortName") or "").strip()
        if n and n not in tv:
            tv.append(n)
    out["tv"] = tv

    # ── cuotas ESPN (respaldo) ───────────────────────────────────
    pick = (data.get("pickcenter") or [])
    if pick:
        p = pick[0]
        h = american_to_decimal((p.get("homeTeamOdds") or {}).get("moneyLine"))
        a = american_to_decimal((p.get("awayTeamOdds") or {}).get("moneyLine"))
        d = american_to_decimal((p.get("drawOdds") or {}).get("moneyLine"))
        probs = probabilities(h, d, a)
        if probs:
            out["odds"] = {
                "home": h, "draw": d, "away": a,
                "ph": probs[0], "pd": probs[1], "pa": probs[2],
                "book": (p.get("provider") or {}).get("name") or "",
            }
    return out


def search_365(slug, home_name, home_abbr, away_name, away_abbr, iso_date):
    comp = LEAGUE_365.get(slug)
    if not comp:
        return None
    try:
        start = iso_date[:10]
        import datetime
        d0 = datetime.date.fromisoformat(start)
        date_from = (d0 - datetime.timedelta(days=2)).isoformat()
        date_to = (d0 + datetime.timedelta(days=2)).isoformat()
    except Exception:
        date_from = date_to = iso_date[:10]

    base = "https://webws.365scores.com/web/games/%s/?appTypeId=5&langId=14&timezoneName=America%%2FLima&userCountryId=112&competitions=%s"
    urls = [
        base % ("results", comp) + "&startDate=%s&endDate=%s" % (date_from, date_to),
        base % ("fixtures", comp) + "&startDate=%s&endDate=%s" % (date_from, date_to),
        ("https://webws.365scores.com/web/games/current/?appTypeId=5&langId=14&timezoneName=America%%2FLima&userCountryId=112&competitions=%s" % comp),
    ]

    def safe(u):
        try:
            return get(u)
        except Exception:
            return {}

    games = {}
    with ThreadPoolExecutor(max_workers=3) as ex:
        for resp in ex.map(safe, urls):
            for g in (resp.get("games") or []):
                gid = g.get("id")
                if gid and gid not in games:
                    games[gid] = g

    best, best_score = None, 0.0
    for g in games.values():
        gh, ga = g.get("homeCompetitor") or {}, g.get("awayCompetitor") or {}
        s1 = (team_score(home_name, home_abbr, gh) + team_score(away_name, away_abbr, ga)) / 2.0
        s2 = (team_score(home_name, home_abbr, ga) + team_score(away_name, away_abbr, gh)) / 2.0
        score = max(s1, s2)
        if score > best_score:
            best_score, best = score, g
    if best and best_score >= 0.7:
        return best, best_score >= 0.7 and (team_score(home_name, home_abbr, best.get("awayCompetitor") or {}) > team_score(home_name, home_abbr, best.get("homeCompetitor") or {}))
    return None, False


def translate_reason(s):
    s = (s or "").strip()
    table = {
        "Broken nose": "Nariz rota",
        "Muscle injury": "Lesión muscular",
        "Hamstring Injury": "Lesión en el muslo",
        "Hamstring injury": "Lesión en el muslo",
        "Cruciate ligament injury": "Lesión de ligamentos cruzados",
        "Ankle injury": "Lesión de tobillo",
        "Knee injury": "Lesión de rodilla",
        "Groin injury": "Lesión en la ingle",
        "Calf injury": "Lesión en el gemelo",
        "Thigh injury": "Lesión en el muslo",
        "Back injury": "Lesión de espalda",
        "Head injury": "Lesión en la cabeza",
        "Foot injury": "Lesión en el pie",
        "Suspended": "Suspendido",
        "Illness": "Enfermedad",
        "Personal reasons": "Motivos personales",
    }
    return table.get(s, s)


def translate_return(s):
    s = (s or "").strip()
    if not s:
        return ""
    low = s.lower()
    if low in ("out for season", "fuera de la temporada"):
        return "Fuera de la temporada"
    if low in ("back in training", "de vuelta a los entrenamientos"):
        return "De vuelta a los entrenamientos"
    if low in ("unknown", "desconocido"):
        return "Sin fecha"
    m = re.match(r"about\s+(\d+)\s*-\s*(\d+)\s*weeks?", low)
    if m:
        return "Aprox. %s-%s semanas" % (m.group(1), m.group(2))
    m = re.match(r"about\s+(\d+)\s*weeks?", low)
    if m:
        return "Aprox. %s semanas" % m.group(1)
    m = re.match(r"about\s+(\d+)\s*months?", low)
    if m:
        return "Aprox. %s meses" % m.group(1)
    if low in ("about a week", "about one week"):
        return "Aprox. 1 semana"
    if low in ("about a month", "about one month"):
        return "Aprox. 1 mes"
    m = re.match(r"about\s+(\d+)\s*days?", low)
    if m:
        return "Aprox. %s días" % m.group(1)
    months = {
        "january": "enero", "february": "febrero", "march": "marzo",
        "april": "abril", "may": "mayo", "june": "junio", "july": "julio",
        "august": "agosto", "september": "septiembre", "october": "octubre",
        "november": "noviembre", "december": "diciembre",
        "enero": "enero", "febrero": "febrero", "marzo": "marzo",
        "abril": "abril", "mayo": "mayo", "junio": "junio", "julio": "julio",
        "agosto": "agosto", "septiembre": "septiembre", "setiembre": "septiembre",
        "octubre": "octubre", "noviembre": "noviembre", "diciembre": "diciembre",
    }
    m = re.match(r"(early|mid|late)\s+([a-záéíóú]+)\s+(\d{4})", low)
    if m and m.group(2) in months:
        when = {"early": "Principios", "mid": "Mediados", "late": "Fines"}[m.group(1)]
        return "%s de %s de %s" % (when, months[m.group(2)], m.group(3))
    m = re.match(r"([a-záéíóú]+)\s+(\d{4})", low)
    if m and m.group(1) in months:
        return "%s de %s" % (months[m.group(1)].capitalize(), m.group(2))
    return s


def parse_365(game, swapped):
    out = {}
    out["game365id"] = str(game.get("id") or "")
    out["tv"] = []

    # marcador/estado 365 (respaldo cuando no hay resumen de ESPN,
    # p. ej. partidos lejanos abiertos desde la vista de la liga)
    def _comp(c):
        tid = c.get("id")
        ver = c.get("imageVersion") or 1
        logo = ("https://imagecache.365scores.com/image/upload/f_png,w_96,h_96,"
                "c_limit,q_auto:eco,dpr_2/v1/Competitors/%s?imageVersion=%s" % (tid, ver)) if tid else ""
        sc = c.get("score")
        return {
            "name": c.get("name") or c.get("longName") or "",
            "short": c.get("shortName") or c.get("name") or "",
            "abbr": c.get("symbolicName") or "",
            "logo": logo,
            "score": "" if (sc is None or sc == -1 or sc == -1.0) else str(int(sc)),
        }

    _h = game.get("homeCompetitor") or {}
    _a = game.get("awayCompetitor") or {}
    if swapped:
        _h, _a = _a, _h
    out["home365"] = _comp(_h)
    out["away365"] = _comp(_a)
    _grp = game.get("statusGroup")
    if _grp == 4 or "final" in (game.get("statusText") or "").lower():
        out["state365"] = "post"
    elif _grp == 3:
        out["state365"] = "in"
    else:
        out["state365"] = "pre"
    out["detail365"] = game.get("shortStatusText") or game.get("statusText") or ""
    out["clock365"] = game.get("gameTimeDisplay") or ""

    for n in (game.get("tvNetworks") or []):
        name = (n.get("name") or "").strip()
        if name and name not in out["tv"]:
            out["tv"].append(name)

    # cuotas 1X2 de bet365 (u otra casa)
    odds = None
    for pred in ((game.get("promotedPredictions") or {}).get("predictions") or []):
        o = pred.get("odds") or {}
        lt = o.get("lineType") or {}
        if lt.get("id") != 1 and "result" not in (lt.get("name") or "").lower():
            continue
        vals = {}
        for op in (o.get("options") or []):
            dec = ((op.get("rate") or {}).get("decimal"))
            if dec:
                vals[(op.get("name") or "").upper()] = float(dec)
        h, d, a = vals.get("1"), vals.get("X"), vals.get("2")
        if h and d and a:
            if swapped:
                h, a = a, h
            probs = probabilities(h, d, a)
            if probs:
                odds = {
                    "home": h, "draw": d, "away": a,
                    "ph": probs[0], "pd": probs[1], "pa": probs[2],
                    "book": (o.get("bookmaker") or {}).get("name") or "",
                }
                break
    if odds:
        out["odds"] = odds

    # alineaciones 365 (respaldo)
    mmap = {}
    for m in (game.get("members") or []):
        if "id" in m:
            mmap[m["id"]] = m
    lineups = {}
    coaches = {}
    missing = {}
    side_of = {}
    if swapped:
        side_of = {"homeCompetitor": "away", "awayCompetitor": "home"}
    else:
        side_of = {"homeCompetitor": "home", "awayCompetitor": "away"}
    for key, side in side_of.items():
        c = game.get(key) or {}
        l = c.get("lineups") or {}
        rows = l.get("members") or []
        starters, subs, out_players = [], [], []
        pos_es = {
            "Goalkeeper": "Arquero", "Defender": "Defensor",
            "Midfielder": "Mediocampista", "Attacker": "Delantero",
        }
        for m in rows:
            member = mmap.get(m.get("id")) or {}
            name = member.get("name")
            if not name:
                continue
            pos_name = (m.get("position") or {}).get("name") or ""
            status = m.get("statusText") or ""
            if status == "Management":
                coaches[side] = {"name": name, "pos": "Director técnico"}
                continue
            if status in ("Missing", "Doubtful"):
                inj = m.get("injury") or {}
                out_players.append({
                    "name": name,
                    "num": str(member.get("jerseyNumber") or ""),
                    "pos": pos_es.get(pos_name, pos_name) if pos_name else "",
                    "status": "doubtful" if status == "Doubtful" else "missing",
                    "reason": translate_reason(inj.get("reason")),
                    "return": translate_return(inj.get("expectedReturn")),
                })
                continue
            entry = {
                "num": str(member.get("jerseyNumber") or ""),
                "name": name,
                "pos": pos_es.get(pos_name, pos_name),
                "posAbbr": "",
                "_line": (m.get("yardFormation") or {}).get("line") or 9,
                "_side": (m.get("yardFormation") or {}).get("fieldSide") or 50,
            }
            if status == "Starting":
                starters.append(entry)
            elif status in ("Bench", "Substitute"):
                subs.append(entry)
        starters.sort(key=lambda x: (x["_line"], x["_side"]))
        subs.sort(key=lambda x: (x["_line"], x["_side"]))
        missing[side] = out_players
        if starters:
            lineups[side] = {
                "team": c.get("name") or "",
                "formation": l.get("formation") or "",
                "starters": starters,
                "subs": subs,
            }
    if lineups:
        out["lineups365"] = lineups
    if coaches:
        out["coach365"] = coaches
    if missing:
        out["missing365"] = missing

    # eventos 365 (respaldo)
    evs = []
    for e in (game.get("events") or []):
        et = (e.get("eventType") or {})
        en = (et.get("name") or "").lower()
        if et.get("id") == 1 or "goal" in en:
            kind = "goal"
        elif "yellow" in en:
            kind = "yellow"
        elif "red" in en:
            kind = "red"
        elif "substitution" in en:
            kind = "sub"
        else:
            continue
        cid = e.get("competitorId")
        home_id = (game.get("homeCompetitor") or {}).get("id")
        side = "home" if cid == home_id else "away"
        if swapped:
            side = "away" if side == "home" else "home"
        team_name = ((game.get("homeCompetitor") if cid == home_id else game.get("awayCompetitor")) or {}).get("name") or ""
        player = (mmap.get(e.get("playerId")) or {}).get("name") or ""
        assists = [mmap.get(x, {}).get("name") for x in (e.get("extraPlayers") or [])]
        assists = [x for x in assists if x]
        evs.append({
            "id": "365-" + str(e.get("order") or e.get("id") or len(evs)),
            "type": kind,
            "clock": e.get("gameTimeDisplay") or "",
            "team": side,
            "teamName": team_name,
            "player": player,
            "assist": assists[0] if (assists and kind == "goal") else "",
            "text": "",
        })
    if evs:
        out["events365"] = evs
    return out


def clean_tv_name(name):
    n = re.sub(r"\s+", " ", (name or "")).strip()
    n = re.sub(r"\s*\[[^\]]*\]$", "", n)
    return n


def fetch_tv_multi(game_id):
    """TV del mismo partido en varios países; agrupa cadenas y regiones."""
    def one(item):
        cid, cc = item
        try:
            url = ("https://webws.365scores.com/web/game/?gameId=%s&appTypeId=5&langId=1"
                   "&timezoneName=America%%2FLima&userCountryId=%s" % (game_id, cid))
            gd = (get(url, timeout=10) or {}).get("game") or {}
            names = [clean_tv_name(t.get("name")) for t in (gd.get("tvNetworks") or [])]
            return cc, [n for n in names if n]
        except Exception:
            return cc, []

    groups = {}
    order = []
    with ThreadPoolExecutor(max_workers=8) as ex:
        for cc, names in ex.map(one, TV_COUNTRIES):
            for n in names:
                key = n.lower()
                if key not in groups:
                    groups[key] = {"name": n, "cc": []}
                    order.append(key)
                if cc not in groups[key]["cc"]:
                    groups[key]["cc"].append(cc)

    out = []
    for key in order:
        g = groups[key]
        out.append("%s (%s)" % (g["name"], ", ".join(g["cc"])))
    return out


def filter_ref(refs, actual):
    out = []
    for r in refs:
        base = re.split(r"\s*\(", r)[0].strip().lower()
        tokens = [t for t in re.split(r"[^a-z0-9]+", base) if len(t) >= 3]
        dup = False
        for a in actual:
            al = a.lower()
            for t in tokens:
                if t in al:
                    dup = True
                    break
            if dup:
                break
        if not dup:
            out.append(r)
    return out


def main():
    args = sys.argv[1:]
    if len(args) < 9:
        print(json.dumps({"ok": False, "error": "faltan argumentos"}))
        return
    slug, event_id, home_name, away_name, home_abbr, away_abbr, iso_date, state, league_name = args[:9]
    game365 = args[9] if len(args) > 9 else ""
    # refresco = el caller ya pasó el id 365 (conserva TV ya mostrada);
    # el id "365:<n>" de la vista de liga es primera carga, no refresco
    is_refresh = len(game365) > 0
    if event_id.startswith("365:") and not game365:
        game365 = event_id[4:]
    espn_id = event_id if event_id.isdigit() else ""

    result = {
        "ok": False,
        "league": league_name,
        "state": state,
        "game365id": game365,
        "home": {"name": home_name, "short": home_name, "abbr": home_abbr, "logo": "", "score": ""},
        "away": {"name": away_name, "short": away_name, "abbr": away_abbr, "logo": "", "score": ""},
        "detail": "",
        "clock": "",
        "stats": [],
        "lineups": {},
        "coach": {},
        "missing": {},
        "events": [],
        "news": [],
        "tv": [],
        "tvRef": [],
        "odds": None,
        "venue": "",
        "attendance": "",
    }

    espn_url = ("https://site.api.espn.com/apis/site/v2/sports/soccer/%s/summary?event=%s&region=pe&lang=es"
                % (urllib.parse.quote(slug), urllib.parse.quote(espn_id)))

    espn = None
    if espn_id:
        try:
            espn = parse_espn(get(espn_url), home_abbr, away_abbr)
        except Exception as e:
            result["error"] = "ESPN: %s" % e

    if espn:
        for k in ("home", "away", "detail", "clock", "stats", "lineups", "events", "news", "tv", "venue", "attendance"):
            result[k] = espn.get(k, result[k])
        if espn.get("state"):
            result["state"] = espn["state"]
        if espn.get("odds"):
            result["odds"] = espn["odds"]
        result["ok"] = True

    # enriquecer con 365Scores
    try:
        swapped = False
        if not game365:
            g, swapped = search_365(slug, home_name, home_abbr, away_name, away_abbr, iso_date)
            if g:
                game365 = str(g.get("id") or "")
                result["game365id"] = game365
        if game365:
            url = ("https://webws.365scores.com/web/game/?gameId=%s&appTypeId=5&langId=14"
                   "&timezoneName=America%%2FLima&userCountryId=112" % game365)
            gd = (get(url) or {}).get("game") or {}
            gh = gd.get("homeCompetitor") or {}
            ga = gd.get("awayCompetitor") or {}
            s1 = team_score(home_name, home_abbr, gh) + team_score(away_name, away_abbr, ga)
            s2 = team_score(home_name, home_abbr, ga) + team_score(away_name, away_abbr, gh)
            swapped = s2 > s1
            extra = parse_365(gd, swapped)
            result["game365id"] = extra.get("game365id") or game365
            if not result.get("ok"):
                # sin ESPN: el detalle se arma con los datos de 365
                if extra.get("home365"):
                    result["home"] = extra["home365"]
                    if not result["home"].get("abbr"):
                        result["home"]["abbr"] = home_abbr
                if extra.get("away365"):
                    result["away"] = extra["away365"]
                    if not result["away"].get("abbr"):
                        result["away"]["abbr"] = away_abbr
                if extra.get("state365"):
                    result["state"] = extra["state365"]
                if extra.get("detail365"):
                    result["detail"] = extra["detail365"]
                if extra.get("clock365"):
                    result["clock"] = extra["clock365"]
                result["ok"] = True
                result.pop("error", None)
            if extra.get("tv"):
                result["tv"] = extra["tv"]
            if extra.get("odds"):
                result["odds"] = extra["odds"]
            nstart = sum(len((v or {}).get("starters") or [])
                         for v in (result.get("lineups") or {}).values())
            if nstart == 0 and extra.get("lineups365"):
                result["lineups"] = extra["lineups365"]
            if extra.get("coach365"):
                result["coach"] = extra["coach365"]
            if extra.get("missing365"):
                result["missing"] = extra["missing365"]
            if not result.get("events") and extra.get("events365"):
                result["events"] = extra["events365"]
    except Exception as e:
        result["warn365"] = str(e)

    # TV ampliada (varios países) solo en la primera carga; en los refrescos
    # se conserva la que ya tenía la vista para no repetir 13 peticiones.
    if result.get("game365id"):
        if is_refresh:
            result["tvCached"] = True
            result["tv"] = []
            result["tvRef"] = []
        else:
            try:
                multi_tv = fetch_tv_multi(result["game365id"])
                if multi_tv:
                    result["tv"] = multi_tv
            except Exception as e:
                result["warnTv"] = str(e)
            refs = list(TV_REF.get(slug, []))
            if slug in ("fifa.friendly", "fifa.worldq.conmebol", "fifa.worldq.uefa",
                        "uefa.nations", "conmebol.america", "fifa.world"):
                refs += TV_REF_SELECCIONES
            if "peru" in norm(home_name) or "peru" in norm(away_name):
                refs += TV_REF_PERU
            result["tvRef"] = filter_ref(refs, result.get("tv") or [])
            result["tvFull"] = True

    # porcentajes enteros coherentes
    if result.get("odds"):
        o = result["odds"]
        p = [int(o.get("ph") or 0), int(o.get("pd") or 0), int(o.get("pa") or 0)]
        if sum(p) == 0:
            result["odds"] = None
        else:
            d = 100 - sum(p)
            p[p.index(max(p))] += d
            o["ph"], o["pd"], o["pa"] = p

    print(json.dumps(result, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
