#!/usr/bin/env python3
"""Ficha completa de un equipo: colores/emblemas, estadio, plantilla,
noticias, próximos partidos, entrenador actual (365), entrenadores y
jugadores históricos, frase y cántico del equipo.

Uso: team.py <slug> <teamId> <nombre> <grupo>
  grupo = liga (clubes) o confederación (selecciones), solo para mostrar.
"""

import sys
import os
import re
import json
import datetime
import subprocess
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roster as roster_mod          # POS_* y get_json
import detail as detail_mod          # norm, team_score, LEAGUE_365, get

# ── frases, cánticos y jugadores históricos (selección curada) ───────────────
# clave = nombre normalizado (sin FC, club, etc., ver detail.norm)
CURADO = {
    "peru": {
        "frase": "¡Arriba Perú! Cómo no te voy a querer.",
        "cantico": "Cómo no te voy a querer, cómo no te voy a querer, si mi vida está contigo, Perú campeón, Perú campeón.",
        "historicos": ["Teófilo Cubillas", "Héctor Chumpitaz", "Hugo Sotil", "Nolberto Solano", "Paolo Guerrero", "Jefferson Farfán"],
    },
    "universitario": {
        "frase": "Y dale U, toda la vida.",
        "cantico": "Y dale U, y dale U, la U, la U, Universitario campeón.",
        "historicos": ["Lolo Fernández", "Héctor Chumpitaz", "Ángel Uribe", "José Luis Carranza"],
    },
    "alianza lima": {
        "frase": "Arriba Alianza, corazón.",
        "cantico": "Arriba Alianza, arriba Alianza, corazón, corazón, Alianza Lima campeón.",
        "historicos": ["Alejandro Villanueva", "Teófilo Cubillas", "Hugo Sotil", "Waldir Sáenz", "Jefferson Farfán"],
    },
    "sporting cristal": {
        "frase": "Fuerza Cristal, raza celeste.",
        "cantico": "Fuerza Cristal, fuerza Cristal, raza celeste, raza celeste.",
        "historicos": ["Alberto Gallardo", "Alfredo Quesada", "Nolberto Solano", "Flavio Maestri"],
    },
    "manchester united": {
        "frase": "Glory, glory, Man United.",
        "cantico": "Glory, glory, Man United. Glory, glory, Man United. Glory, glory, Man United, y los Rojos siguen marchando.",
        "historicos": ["George Best", "Bobby Charlton", "Eric Cantona", "Ryan Giggs", "Paul Scholes", "Cristiano Ronaldo"],
    },
    "liverpool": {
        "frase": "You'll never walk alone.",
        "cantico": "Camina, camina, con esperanza en tu corazón, y nunca caminarás solo, Liverpool, Liverpool.",
        "historicos": ["Kenny Dalglish", "Steven Gerrard", "Ian Rush", "Mohamed Salah"],
    },
    "manchester city": {
        "frase": "Blue Moon.",
        "cantico": "Blue Moon, te vi parado solo, sin un sueño en tu corazón, sin un amor del tuyo en la vida.",
        "historicos": ["Colin Bell", "Sergio Agüero", "Vincent Kompany", "David Silva"],
    },
    "arsenal": {
        "frase": "Arsenal, Arsenal, Arsenal.",
        "cantico": "Arsenal, Arsenal, Arsenal, el equipo rojo y blanco de Londres.",
        "historicos": ["Thierry Henry", "Dennis Bergkamp", "Patrick Vieira", "Tony Adams", "Ian Wright"],
    },
    "chelsea": {
        "frase": "Keep the blue flag flying high.",
        "cantico": "Sigue izando muy alto la bandera azul, Chelsea, Chelsea, el equipo de Stamford Bridge.",
        "historicos": ["Frank Lampard", "John Terry", "Didier Drogba", "Gianfranco Zola", "Eden Hazard"],
    },
    "tottenham hotspur": {
        "frase": "Come on you Spurs.",
        "cantico": "Vamos ustedes Spurs, vamos ustedes Spurs, el equipo blanco de Tottenham.",
        "historicos": ["Jimmy Greaves", "Glenn Hoddle", "Gareth Bale", "Harry Kane", "Danny Blanchflower"],
    },
    "barcelona": {
        "frase": "Més que un club.",
        "cantico": "¡Barça, Barça, Barça! ¡Barça, Barça, Barça! El equipo blaugrana tiene que ganar.",
        "historicos": ["Lionel Messi", "Johan Cruyff", "Ronaldinho", "Xavi Hernández", "Andrés Iniesta", "Carles Puyol"],
    },
    "real madrid": {
        "frase": "¡Hala Madrid! Y nada más.",
        "cantico": "Hala Madrid, Hala Madrid, el equipo blanco, el equipo del Bernabéu, Hala Madrid.",
        "historicos": ["Alfredo Di Stéfano", "Cristiano Ronaldo", "Raúl González", "Zinedine Zidane", "Ferenc Puskás", "Sergio Ramos"],
    },
    "atletico madrid": {
        "frase": "¡Aúpa Atleti!",
        "cantico": "Atleti, Atleti, Atlético de Madrid, Atleti, Atleti, corazón de campeón.",
        "historicos": ["Luis Aragonés", "Fernando Torres", "Antoine Griezmann", "Koke Resurrección", "Adelardo Rodríguez"],
    },
    "sevilla": {
        "frase": "El equipo de la avenida.",
        "cantico": "Sevilla, Sevilla, Sevilla, el equipo de la avenida.",
        "historicos": ["Jesús Navas", "Ivan Rakitić", "Frédéric Kanouté", "Antonio Puerta"],
    },
    "athletic bilbao": {
        "frase": "Aupa Athletic!",
        "cantico": "Aupa Athletic, aupa Athletic, el equipo de San Mamés.",
        "historicos": ["Telmo Zarra", "José Ángel Iríbar", "Dani", "Javi Martínez"],
    },
    "bayern munich": {
        "frase": "El gigante bávaro.",
        "cantico": "¡Bayern, Bayern! El equipo de Múnich tiene que ganar, ¡Bayern, Bayern!",
        "historicos": ["Franz Beckenbauer", "Gerd Müller", "Oliver Kahn", "Philipp Lahm", "Thomas Müller"],
    },
    "borussia dortmund": {
        "frase": "Echte Liebe (Amor verdadero).",
        "cantico": "Borussia, Borussia, Borussia Dortmund, el equipo amarillo y negro.",
        "historicos": ["Michael Zorc", "Matthias Sammer", "Marco Reus", "Mats Hummels"],
    },
    "inter": {
        "frase": "Pazza Inter, ámala.",
        "cantico": "Inter, Inter, el equipo nerazzurri de Milán, Inter, Inter.",
        "historicos": ["Giuseppe Meazza", "Javier Zanetti", "Ronaldo Nazário", "Samuel Eto'o"],
    },
    "internazionale": {
        "frase": "Pazza Inter, ámala.",
        "cantico": "Inter, Inter, el equipo nerazzurri de Milán, Inter, Inter.",
        "historicos": ["Giuseppe Meazza", "Javier Zanetti", "Ronaldo Nazário", "Samuel Eto'o"],
    },
    "milan": {
        "frase": "Siempre Milan.",
        "cantico": "Milan, Milan, solo contigo, Milan, Milan, siempre contigo.",
        "historicos": ["Paolo Maldini", "Franco Baresi", "Kaká", "Clarence Seedorf", "Andriy Shevchenko"],
    },
    "juventus": {
        "frase": "¡Vinciamo noi! (¡Ganamos nosotros!)",
        "cantico": "Juventus, Juventus, el equipo bianconero de Turín, Juventus campeón.",
        "historicos": ["Alessandro Del Piero", "Gianluigi Buffon", "Michel Platini", "David Trezeguet"],
    },
    "napoli": {
        "frase": "Forza Napoli!",
        "cantico": "Forza Napoli, forza Napoli, el equipo azul de la ciudad.",
        "historicos": ["Diego Armando Maradona", "Marek Hamšík", "Antonio Juliano", "Bruno Giordano"],
    },
    "roma": {
        "frase": "Forza Roma, giallorossi.",
        "cantico": "Forza Roma, forza Roma, el equipo de la capital, Forza Roma.",
        "historicos": ["Francesco Totti", "Daniele De Rossi", "Giuseppe Giannini", "Bruno Conti"],
    },
    "paris saint germain": {
        "frase": "Allez Paris Saint-Germain!",
        "cantico": "Allez Paris Saint-Germain, allez Paris, el equipo de la capital francesa.",
        "historicos": ["Thiago Silva", "Zlatan Ibrahimović", "Ronaldinho", "Kylian Mbappé", "Marquinhos"],
    },
    "argentina": {
        "frase": "¡Vamos Argentina!",
        "cantico": "Argentina, Argentina, Argentina campeón, Argentina, Argentina, en el corazón.",
        "historicos": ["Diego Armando Maradona", "Lionel Messi", "Mario Kempes", "Gabriel Batistuta", "Juan Román Riquelme", "Ubaldo Fillol"],
    },
    "brasil": {
        "frase": "¡Vai, Brasil!",
        "cantico": "Brasil, Brasil, Brasil campeón, verde y amarillo en el corazón.",
        "historicos": ["Pelé", "Garrincha", "Ronaldo Nazário", "Ronaldinho", "Romário", "Kaká"],
    },
    "brazil": {
        "frase": "¡Vai, Brasil!",
        "cantico": "Brasil, Brasil, Brasil campeón, verde y amarillo en el corazón.",
        "historicos": ["Pelé", "Garrincha", "Ronaldo Nazário", "Ronaldinho", "Romário", "Kaká"],
    },
    "espana": {
        "frase": "¡A por ellos! ¡Oé, oé, oé!",
        "cantico": "Oé, oé, oé, España, España, a por ellos, a por ellos.",
        "historicos": ["Xavi Hernández", "Andrés Iniesta", "Iker Casillas", "Raúl González", "David Villa", "Fernando Torres"],
    },
    "francia": {
        "frase": "Allez les Bleus!",
        "cantico": "Allez les Bleus, allez les Bleus, Francia, Francia, campeón.",
        "historicos": ["Zinedine Zidane", "Michel Platini", "Thierry Henry", "Kylian Mbappé", "Lilian Thuram"],
    },
    "inglaterra": {
        "frase": "Come on England!",
        "cantico": "Inglaterra, Inglaterra, Inglaterra, el equipo de los Tres Leones.",
        "historicos": ["Bobby Charlton", "Gary Lineker", "Paul Gascoigne", "Wayne Rooney", "Harry Kane"],
    },
    "alemania": {
        "frase": "¡Deutschland! (¡Alemania!)",
        "cantico": "Alemania, Alemania, la Mannschaft tiene que ganar.",
        "historicos": ["Franz Beckenbauer", "Gerd Müller", "Lothar Matthäus", "Miroslav Klose", "Bastian Schweinsteiger"],
    },
    "italia": {
        "frase": "Forza Azzurri!",
        "cantico": "Forza Azzurri, forza Azzurri, Italia, Italia, campeón.",
        "historicos": ["Paolo Rossi", "Gianluigi Buffon", "Paolo Maldini", "Roberto Baggio", "Francesco Totti"],
    },
    "portugal": {
        "frase": "Força, Portugal!",
        "cantico": "Portugal, Portugal, Portugal campeón, verde y rojo en el corazón.",
        "historicos": ["Cristiano Ronaldo", "Eusébio", "Luís Figo", "Rui Costa"],
    },
    "paises bajos": {
        "frase": "Hup Holland Hup!",
        "cantico": "Holanda, Holanda, la Naranja Mecánica tiene que ganar.",
        "historicos": ["Johan Cruyff", "Dennis Bergkamp", "Ruud Gullit", "Marco van Basten"],
    },
    "colombia": {
        "frase": "¡Vamos Colombia!",
        "cantico": "Colombia, Colombia, Colombia campeón, amarillo azul y rojo en el corazón.",
        "historicos": ["Carlos Valderrama", "Faustino Asprilla", "Radamel Falcao", "James Rodríguez"],
    },
    "chile": {
        "frase": "¡Vamos Chile!",
        "cantico": "Chile, Chile, Chile campeón, la Roja en el corazón.",
        "historicos": ["Marcelo Salas", "Iván Zamorano", "Leonel Sánchez", "Alexis Sánchez"],
    },
    "uruguay": {
        "frase": "¡Vamos Uruguay, celeste!",
        "cantico": "Uruguay, Uruguay, Uruguay campeón, la celeste del Río de la Plata.",
        "historicos": ["Enzo Francescoli", "Diego Forlán", "Luis Suárez", "Edinson Cavani"],
    },
    "mexico": {
        "frase": "¡Vamos México!",
        "cantico": "México, México, México campeón, verde blanco y rojo en el corazón.",
        "historicos": ["Hugo Sánchez", "Jared Borgetti", "Cuauhtémoc Blanco", "Javier Hernández"],
    },
    "japon": {
        "frase": "¡Vamos Japón! (Gambare Nippon)",
        "cantico": "Japón, Japón, Japón campeón, el equipo del sol naciente.",
        "historicos": ["Hidetoshi Nakata", "Keisuke Honda", "Shinji Kagawa"],
    },
}


def get_json(url, timeout=14):
    return detail_mod.get(url, timeout=timeout)


def site_url(slug, path):
    return ("https://site.api.espn.com/apis/site/v2/sports/soccer/%s/%s"
            % (urllib.parse.quote(str(slug)), path))


def parse_players(roster_raw):
    out = []
    for p in (roster_raw.get("athletes") or []):
        pos_info = p.get("position") or {}
        pos_abbr = (pos_info.get("abbreviation") or "").upper()
        pos = roster_mod.POS_EN.get(pos_info.get("name") or "")
        if not pos:
            pos = roster_mod.POS_ALIAS.get(pos_info.get("displayName") or "")
        if not pos:
            pos = roster_mod.POS_ES.get(pos_abbr, "Otro")
        num = p.get("jersey")
        if num is None:
            num = p.get("jerseyNumber")
        name = p.get("displayName") or p.get("fullName") or ""
        if name:
            out.append({
                "num": "" if num is None else str(num),
                "name": name,
                "pos": pos,
                "posAbbr": pos_abbr,
                "age": p.get("age") or "",
            })
    out.sort(key=lambda x: (
        roster_mod.POS_ORDER.get(x["pos"], 9),
        999 if x["num"] == "" else int(x["num"]) if str(x["num"]).isdigit() else 998,
        x["name"],
    ))
    return out


def parse_news(slug, team_id):
    try:
        d = get_json(site_url(slug, "news?team=%s&limit=8&region=pe&lang=es" % urllib.parse.quote(str(team_id))))
    except Exception:
        return []
    out = []
    for a in (d.get("articles") or []):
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
        out.append({
            "headline": a.get("headline") or "",
            "description": a.get("description") or "",
            "image": img,
            "published": a.get("published") or "",
            "source": a.get("source") or "ESPN",
            "link": ((a.get("links") or {}).get("web") or {}).get("href") or "",
        })
        if len(out) >= 8:
            break
    return out


def _team_obj(c, scores):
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


def _score_val(v):
    if isinstance(v, dict):
        dv = v.get("displayValue")
        if dv is not None:
            return str(dv)
        val = v.get("value")
        return "" if val is None else str(int(val)) if float(val).is_integer() else str(val)
    if v is None or v == "":
        return ""
    return str(v)


def _parse_events(events, slug, league_label):
    out = []
    for ev in (events or []):
        comp = (ev.get("competitions") or [{}])[0]
        comps = comp.get("competitors") or []
        home = next((c for c in comps if c.get("homeAway") == "home"), None)
        away = next((c for c in comps if c.get("homeAway") == "away"), None)
        if not home or not away:
            continue
        st = (((comp.get("status") or {}).get("type")) or ((ev.get("status") or {}).get("type")) or {})
        state = st.get("state") if st.get("state") in ("in", "post") else "pre"
        hs = _score_val(home.get("score"))
        aws = _score_val(away.get("score"))
        out.append({
            "id": str(ev.get("id") or ""),
            "game365id": "",
            "slug": slug,
            "league": league_label,
            "group": "",
            "date": ev.get("date") or "",
            "state": state,
            "detail": st.get("shortDetail") or st.get("detail") or "",
            "clock": "",
            "home": _team_obj(home, True),
            "away": _team_obj(away, True),
            "homeScore": hs,
            "awayScore": aws,
            "isPeru": False,
        })
    out.sort(key=lambda m: m["date"])
    return out


def parse_schedule(slug, team_id, league_label):
    try:
        d = get_json(site_url(slug, "teams/%s/schedule?region=pe&lang=es" % urllib.parse.quote(str(team_id))))
    except Exception:
        return []
    now = datetime.datetime.now(datetime.timezone.utc)
    out = _parse_events(d.get("events") or [], slug, league_label)
    past = [m for m in out if m["date"] and m["date"][:10] < now.date().isoformat()]
    future = [m for m in out if m["date"] and m["date"][:10] >= now.date().isoformat()]
    if not future and slug != "fifa.friendly":
        # selecciones: el próximo partido suele estar en Amistosos
        try:
            d2 = get_json(site_url("fifa.friendly", "teams/%s/schedule?region=pe&lang=es" % urllib.parse.quote(str(team_id))))
            fut2 = [m for m in _parse_events(d2.get("events") or [], "fifa.friendly", league_label)
                    if m["date"] and m["date"][:10] >= now.date().isoformat()]
            future = fut2[:8]
        except Exception:
            pass
    if not future:
        future = future_via_scoreboard(slug, team_id, league_label)[:8]
    return past[-5:] + future[:8]


def wiki_get(url):
    import urllib.request as _u
    import urllib.error as _e
    import time as _t
    headers = {"User-Agent": "FutbolQuickshell/1.0 (widget personal de Quickshell)"}
    for attempt in range(2):
        try:
            req = _u.Request(url, headers=headers)
            with _u.urlopen(req, timeout=12) as r:
                return json.loads(r.read().decode("utf-8", "replace"))
        except _e.HTTPError as ex:
            if ex.code == 429 and attempt == 0:
                _t.sleep(3)
                continue
            raise
    return {}


def stadium_image(venue, city):
    """Foto del estadio desde Wikipedia/Wikimedia Commons (licencias libres).
    ESPN no incluye imágenes de estadios en su API."""
    venue = (venue or "").strip()
    if not venue:
        return {"url": "", "source": ""}
    # Candidatos inequívocos primero ("Estadio X" / "X Stadium"): el título
    # pelado puede resolver a una PERSONA (p. ej. "Santiago Bernabéu" en
    # Wikipedia es el futbolista, no el estadio). Esos se descartan además
    # por la descripción del artículo.
    low = venue.lower()
    candidates = []
    if not low.startswith("estadio"):
        candidates.append(("es", "Estadio " + venue))
    if not low.endswith("stadium"):
        candidates.append(("en", venue + " Stadium"))
    candidates.append(("es", venue))
    candidates.append(("en", venue))
    person_words = ("futbolista", "footballer", "soccer player", "football player",
                    "jugador", "presidente", "empresario", "político", "actor", "cantante")
    for host in ("es", "en"):
        titles = [t for h, t in candidates if h == host]
        if not titles:
            continue
        try:
            u = ("https://%s.wikipedia.org/w/api.php?action=query&prop=pageimages|description"
                 "&pithumbsize=1000&format=json&titles=%s"
                 % (host, urllib.parse.quote("|".join(titles))))
            d = wiki_get(u)
        except Exception:
            continue
        pages = ((d.get("query") or {}).get("pages") or {})
        best = None
        for p in pages.values():
            thumb = (p.get("thumbnail") or {}).get("source") or ""
            if not thumb:
                continue
            if "location_map" in thumb.lower():
                continue  # es el mapa de ubicación del artículo, no una foto
            desc = (p.get("description") or "").lower()
            if any(w in desc for w in person_words):
                continue
            ptitle = (p.get("title") or "").lower()
            explicit = ptitle.startswith("estadio ") or ptitle.endswith(" stadium")
            has_kw = "estadio" in desc or "stadium" in desc or "arena" in desc
            if not explicit and not has_kw:
                continue
            score = (2 if explicit else 0) + (1 if has_kw else 0)
            if best is None or score > best[0]:
                best = (score, thumb, p.get("title") or "")
        if best:
            real_title = best[2]
            return {"url": best[1],
                    "source": "https://%s.wikipedia.org/wiki/%s" % (host, urllib.parse.quote(real_title.replace(" ", "_")))}
    for q in ('"%s" stadium' % venue, "%s estadio %s" % (venue, city or "")):
        try:
            u = ("https://commons.wikimedia.org/w/api.php?action=query&generator=search"
                 "&gsrsearch=%s&gsrnamespace=6&gsrlimit=5&prop=imageinfo&iiprop=url"
                 "&iiurlwidth=1000&format=json" % urllib.parse.quote(q))
            d = wiki_get(u)
            pages = (((d.get("query") or {}).get("pages") or {}).values())
            for p in pages:
                ii = (p.get("imageinfo") or [{}])[0]
                thumb = ii.get("thumburl") or ii.get("url") or ""
                if thumb and thumb.lower().split("?")[0].endswith((".jpg", ".jpeg", ".png", ".webp")):
                    return {"url": thumb, "source": ii.get("descriptionurl") or ""}
        except Exception:
            pass
    return {"url": "", "source": ""}


def future_via_scoreboard(slug, team_id, league_label):
    """El endpoint de calendario viene truncado: buscar en el marcador
    diario de los próximos 21 días los partidos de este equipo."""
    today = datetime.date.today()
    days = [today + datetime.timedelta(days=i) for i in range(22)]

    def one(args):
        day, sl = args
        try:
            d = get_json(site_url(sl, "scoreboard?dates=%s&region=pe&lang=es" % day.strftime("%Y%m%d")), timeout=10)
            evs = []
            for ev in (d.get("events") or []):
                comp = (ev.get("competitions") or [{}])[0]
                ids = [str(((c.get("team") or {}).get("id") or "")) for c in (comp.get("competitors") or [])]
                if str(team_id) in ids:
                    evs.append(ev)
            return _parse_events(evs, sl, league_label)
        except Exception:
            return []

    tasks = [(d, slug) for d in days]
    if slug != "fifa.friendly":
        tasks += [(d, "fifa.friendly") for d in days]
    out = []
    with ThreadPoolExecutor(max_workers=16) as ex:
        for part in ex.map(one, tasks):
            out.extend(part)
    # sin duplicados por id
    seen = set()
    uniq = []
    for m in sorted(out, key=lambda x: x["date"]):
        if m["id"] and m["id"] in seen:
            continue
        seen.add(m["id"])
        uniq.append(m)
    return uniq


def core_team(slug, team_id, year):
    """Estadio y apodo en español desde el core de ESPN (con respaldo)."""
    info = {"venue": "", "city": "", "country": "", "nicknameEs": "", "color": "", "alternateColor": ""}
    if not year:
        try:
            year = datetime.date.today().year
        except Exception:
            year = 2026
    url = ("https://sports.core.api.espn.com/v2/sports/soccer/leagues/%s/seasons/%s/teams/%s"
           "?lang=es&region=pe" % (urllib.parse.quote(str(slug)), year, urllib.parse.quote(str(team_id))))
    try:
        d = get_json(url)
        v = d.get("venue") or {}
        info["venue"] = v.get("fullName") or ""
        addr = v.get("address") or {}
        info["city"] = addr.get("city") or ""
        info["country"] = addr.get("country") or ""
        info["nicknameEs"] = d.get("nickname") or ""
        info["color"] = d.get("color") or ""
        info["alternateColor"] = d.get("alternateColor") or ""
    except Exception:
        pass
    return info


def leaders(slug, team_id, year):
    if not year:
        year = datetime.date.today().year
    url = ("https://sports.core.api.espn.com/v2/sports/soccer/leagues/%s/seasons/%s/types/1/teams/%s/leaders"
           "?lang=es&region=pe" % (urllib.parse.quote(str(slug)), year, urllib.parse.quote(str(team_id))))
    try:
        d = get_json(url)
    except Exception:
        return []
    refs = []
    for cat in (d.get("categories") or []):
        label = cat.get("displayName") or cat.get("name") or ""
        for ld in (cat.get("leaders") or [])[:3]:
            ref = ((ld.get("athlete") or {}).get("$ref") or "")
            refs.append((label, ld.get("displayValue") or "", ref))
    refs = [r for r in refs if r[2]][:8]

    def name_of(item):
        label, disp, ref = item
        try:
            a = get_json(ref.replace("http://", "https://"), timeout=10)
            name = a.get("displayName") or a.get("fullName") or ""
        except Exception:
            name = ""
        return {"name": name, "category": label, "detail": disp}

    if not refs:
        return []
    with ThreadPoolExecutor(max_workers=6) as ex:
        out = [x for x in ex.map(name_of, refs) if x["name"]]
    return out


def current_coach(slug, team_id, team_name, team_abbr):
    """DT actual vía 365Scores: busca el próximo partido del equipo."""
    comp = detail_mod.LEAGUE_365.get(slug)
    if not comp:
        return ""
    today = datetime.date.today()
    urls = [
        "https://webws.365scores.com/web/games/results/?appTypeId=5&langId=14&timezoneName=America%%2FLima&userCountryId=112&competitions=%s&startDate=%s&endDate=%s"
        % (comp, (today - datetime.timedelta(days=35)).isoformat(), today.isoformat()),
        "https://webws.365scores.com/web/games/fixtures/?appTypeId=5&langId=14&timezoneName=America%%2FLima&userCountryId=112&competitions=%s&startDate=%s&endDate=%s"
        % (comp, today.isoformat(), (today + datetime.timedelta(days=30)).isoformat()),
        "https://webws.365scores.com/web/games/current/?appTypeId=5&langId=14&timezoneName=America%%2FLima&userCountryId=112&competitions=%s" % comp,
    ]
    games = []
    for u in urls:
        try:
            games = get_json(u).get("games") or []
        except Exception:
            games = []
        if games:
            break
    best = None
    best_score = 0.0
    for g in games:
        for side_key in ("homeCompetitor", "awayCompetitor"):
            sc = detail_mod.team_score(team_name, team_abbr, g.get(side_key) or {})
            if sc > best_score:
                best_score, best = sc, g
    if not best or best_score < 0.7:
        return ""
    gid = best.get("id")
    if not gid:
        return ""
    try:
        gd = (get_json("https://webws.365scores.com/web/game/?gameId=%s&appTypeId=5&langId=14&timezoneName=America%%2FLima&userCountryId=112" % gid).get("game") or {})
    except Exception:
        return ""
    gh, ga = gd.get("homeCompetitor") or {}, gd.get("awayCompetitor") or {}
    s1 = detail_mod.team_score(team_name, team_abbr, gh)
    s2 = detail_mod.team_score(team_name, team_abbr, ga)
    extra = detail_mod.parse_365(gd, s2 > s1)
    coach = (extra.get("coach365") or {}).get("home") or {}
    return coach.get("name") or ""


MEDIA_EXTS = (".mp3", ".ogg", ".oga", ".wav", ".m4a", ".flac", ".opus")


def _cantico_dirs():
    home = os.path.expanduser("~")
    mine = os.path.join(home, ".config", "quickshell", "futbol", "canticos")
    cache = os.path.join(home, ".cache", "quickshell", "by-shell", "futbol", "canticos")
    return mine, cache


def _resolve_audio_url(url, key):
    """URL -> ruta local descargada (cache) o la URL misma para streaming."""
    url = (url or "").strip()
    if not url:
        return {"audio": "", "source": ""}
    _mine, cache = _cantico_dirs()
    try:
        os.makedirs(cache, exist_ok=True)
    except Exception:
        return {"audio": url, "source": url}
    host = ""
    path = ""
    try:
        parsed = urllib.parse.urlparse(url)
        host = (parsed.hostname or "").lower()
        path = (parsed.path or "").lower()
    except Exception:
        pass
    safe_key = re.sub(r"[^A-Za-z0-9_.-]+", "_", key)
    if "youtube." in host or "youtu.be" in host:
        # extraer audio con yt-dlp y cachear (una sola vez)
        try:
            subprocess.run(
                ["yt-dlp", "-x", "--audio-format", "mp3", "--no-playlist",
                 "-o", os.path.join(cache, safe_key + ".%(ext)s"), url],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=90)
        except Exception:
            pass
        for ext in (".mp3", ".m4a", ".opus", ".ogg"):
            cand = os.path.join(cache, safe_key + ext)
            if os.path.isfile(cand) and os.path.getsize(cand) > 0:
                return {"audio": cand, "source": url}
        return {"audio": url, "source": url}  # mpv lo reproduce en streaming
    ext = next((e for e in MEDIA_EXTS if path.endswith(e)), "")
    if ext:
        dest = os.path.join(cache, safe_key + ext)
        if os.path.isfile(dest) and os.path.getsize(dest) > 0:
            return {"audio": dest, "source": url}
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            total = 0
            with urllib.request.urlopen(req, timeout=30) as r, open(dest, "wb") as f:
                while True:
                    chunk = r.read(65536)
                    if not chunk:
                        break
                    total += len(chunk)
                    if total > 25 * 1024 * 1024:
                        raise ValueError("archivo demasiado grande")
                    f.write(chunk)
            if total > 0:
                return {"audio": dest, "source": url}
        except Exception:
            try:
                if os.path.isfile(dest):
                    os.remove(dest)
            except Exception:
                pass
            return {"audio": url, "source": url}
    return {"audio": url, "source": url}


def cantico_audio(slug, team_id, team_name, curated_url=""):
    """Audio real del cántico: 1) archivo local del usuario, 2) URL en
    canticos/urls.json (clave por id, slug_id o nombre), 3) URL curada.
    Devuelve {"audio": ruta-o-url, "source": texto}. Vacío = usar TTS."""
    mine, _cache = _cantico_dirs()
    key = "%s_%s" % (slug, team_id)
    for cand in (key + ".mp3", key + ".ogg", key + ".oga", key + ".wav",
                 key + ".m4a", key + ".flac", str(team_id) + ".mp3",
                 str(team_id) + ".ogg"):
        p = os.path.join(mine, cand)
        if os.path.isfile(p):
            return {"audio": p, "source": "Archivo local: canticos/" + cand}
    urls = {}
    try:
        with open(os.path.join(mine, "urls.json"), encoding="utf-8") as fh:
            urls = json.load(fh) or {}
    except Exception:
        urls = {}
    wanted = [str(team_id), key, "%s:%s" % (slug, team_id), team_name,
              detail_mod.norm(team_name)]
    url = ""
    for w in wanted:
        v = urls.get(w)
        if isinstance(v, dict):
            v = v.get("url") or ""
        if v:
            url = str(v)
            break
    if not url and curated_url:
        url = curated_url
    if url:
        return _resolve_audio_url(url, key)
    return {"audio": "", "source": ""}


def main():
    args = sys.argv[1:]
    if len(args) < 2:
        print(json.dumps({"ok": False, "error": "faltan argumentos"}))
        return
    slug, team_id = args[0], args[1]
    team_name = args[2] if len(args) > 2 else ""
    group_label = args[3] if len(args) > 3 else ""

    roster_raw = {}
    try:
        roster_raw = get_json(site_url(slug, "teams/%s/roster?region=pe&lang=es" % urllib.parse.quote(str(team_id)))) or {}
    except Exception:
        roster_raw = {}
    team = roster_raw.get("team") or {}
    season = roster_raw.get("season") or {}
    year = season.get("year")

    name = team.get("displayName") or team_name
    players = parse_players(roster_raw)
    coaches_hist = []
    for c in (roster_raw.get("coach") or []):
        nm = ("%s %s" % (c.get("firstName") or "", c.get("lastName") or "")).strip()
        if c.get("displayName"):
            nm = c["displayName"]
        if nm:
            coaches_hist.append(nm)

    def fetch_all():
        with ThreadPoolExecutor(max_workers=5) as ex:
            f_news = ex.submit(parse_news, slug, team_id)
            f_sched = ex.submit(parse_schedule, slug, team_id, group_label or name)
            f_core = ex.submit(core_team, slug, team_id, year)
            f_lead = ex.submit(leaders, slug, team_id, year)
            f_coach = ex.submit(current_coach, slug, team_id, name, team.get("abbreviation") or "")
            return {
                "news": f_news.result(),
                "schedule": f_sched.result(),
                "core": f_core.result(),
                "leaders": f_lead.result(),
                "coachNow": f_coach.result(),
            }

    extra = fetch_all()
    core = extra["core"]
    try:
        stadium = stadium_image(core.get("venue") or "", core.get("city") or "")
    except Exception:
        stadium = {"url": "", "source": ""}

    key = detail_mod.norm(name)
    cur = CURADO.get(key) or {}
    try:
        audio = cantico_audio(slug, team_id, name, cur.get("audio") or "")
    except Exception:
        audio = {"audio": "", "source": ""}
    frase = cur.get("frase") or ("¡Vamos, %s!" % (team.get("shortDisplayName") or name))
    nick = core.get("nicknameEs") or team.get("nickname") or ""
    if cur.get("cantico"):
        cantico = cur["cantico"]
    else:
        base = team.get("shortDisplayName") or name
        tail = (" " + nick) if nick and nick not in base else ""
        cantico = ("¡Vamos %s%s! ¡Vamos %s! A ganar, a ganar, que %s tiene que triunfar."
                   % (base, tail, base, base))

    print(json.dumps({
        "ok": True,
        "team": {
            "id": str(team_id),
            "slug": slug,
            "name": name,
            "short": team.get("shortDisplayName") or name,
            "abbr": team.get("abbreviation") or "",
            "location": team.get("location") or "",
            "group": group_label,
            "logo": team.get("logoDark") or team.get("logo") or "",
            "color": team.get("color") or core.get("color") or "",
            "alternateColor": team.get("alternateColor") or core.get("alternateColor") or "",
            "nickname": nick,
            "venue": core.get("venue") or "",
            "stadiumImage": stadium.get("url") or "",
            "stadiumSource": stadium.get("source") or "",
            "city": core.get("city") or "",
            "country": core.get("country") or "",
            "record": team.get("recordSummary") or "",
            "standing": team.get("standingSummary") or "",
            "season": team.get("seasonSummary") or (season.get("displayName") or ""),
            "isNational": bool(team.get("isNational")),
        },
        "coachNow": extra["coachNow"],
        "coachesHist": coaches_hist,
        "playersHist": cur.get("historicos") or [],
        "leaders": extra["leaders"],
        "frase": frase,
        "cantico": cantico,
        "canticoAudio": audio.get("audio") or "",
        "canticoAudioSource": audio.get("source") or "",
        "players": players,
        "news": extra["news"],
        "schedule": extra["schedule"],
    }, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False))
