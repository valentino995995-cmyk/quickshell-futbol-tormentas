#!/usr/bin/env python3
"""Guarda (o quita) el link de audio del cántico de un equipo.

Uso: set_chant_url.py <slug> <teamId> <nombre> <url>
  url vacía = quitar el link guardado de ese equipo.

Escribe canticos/urls.json con la clave canónica "<slug>_<teamId>" y
quita claves alternativas del mismo equipo (id, nombre) para que no
queden enlaces viejos peleándose. El audio en sí lo descarga team.py
la próxima vez que se abre la ficha (yt-dlp para YouTube, descarga
directa para MP3/OGG...), y queda en caché.
"""

import sys
import os
import json


def canticos_dir():
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.join(os.path.dirname(here), "canticos")


def norm_key(s):
    import unicodedata, re
    s = unicodedata.normalize("NFD", s or "")
    s = "".join(c for c in s if unicodedata.category(c) != "Mn")
    s = s.lower()
    s = re.sub(r"[^a-z0-9]+", " ", s)
    return " ".join(s.split())


def main():
    args = sys.argv[1:]
    if len(args) < 4:
        print(json.dumps({"ok": False, "error": "faltan argumentos"}))
        return
    slug, team_id, name, url = args[0], args[1], args[2], (args[3] or "").strip()

    folder = canticos_dir()
    try:
        os.makedirs(folder, exist_ok=True)
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}))
        return
    path = os.path.join(folder, "urls.json")
    urls = {}
    try:
        with open(path, encoding="utf-8") as fh:
            urls = json.load(fh) or {}
        if not isinstance(urls, dict):
            urls = {}
    except Exception:
        urls = {}

    canon = "%s_%s" % (slug, team_id)
    alt_keys = [str(team_id), canon, "%s:%s" % (slug, team_id), name, norm_key(name)]
    for k in alt_keys:
        urls.pop(k, None)
    if url:
        urls[canon] = url
    try:
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(urls, fh, ensure_ascii=False, indent=2)
            fh.write("\n")
        os.replace(tmp, path)
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e)}))
        return
    print(json.dumps({"ok": True, "saved": bool(url), "count": len(urls)}))


if __name__ == "__main__":
    main()
