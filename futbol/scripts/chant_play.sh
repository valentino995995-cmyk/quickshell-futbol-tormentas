#!/usr/bin/env bash
# Reproduce un archivo de audio (o URL) con el primer reproductor disponible.
f="${1:-}"
[ -n "$f" ] || exit 1
if command -v mpv >/dev/null 2>&1; then
    exec mpv --no-video --really-quiet "$f"
fi
if command -v ffplay >/dev/null 2>&1; then
    exec ffplay -nodisp -autoexit -loglevel quiet "$f"
fi
if command -v mpg123 >/dev/null 2>&1; then
    exec mpg123 -q "$f"
fi
if command -v paplay >/dev/null 2>&1; then
    exec paplay "$f"
fi
exit 127
