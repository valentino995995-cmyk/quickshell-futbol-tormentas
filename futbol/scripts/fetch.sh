#!/usr/bin/env bash
# Descarga los marcadores de todas las competiciones y los une en un único
# JSON: { "slug": <respuesta de ESPN>, ... }
set -u

LEAGUES=(
  uefa.champions eng.1 esp.1 ita.1 ger.1 fra.1 uefa.europa per.1
  fifa.worldq.conmebol fifa.worldq.uefa uefa.nations fifa.friendly
  conmebol.america fifa.world fifa.cwc
)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for slug in "${LEAGUES[@]}"; do
    curl -sS --max-time 12 --compressed \
        "https://site.api.espn.com/apis/site/v2/sports/soccer/$slug/scoreboard" \
        -o "$tmp/$slug.json" &
done
wait

printf '{'
first=1
for slug in "${LEAGUES[@]}"; do
    [ -s "$tmp/$slug.json" ] || continue
    # descarta respuestas que no sean JSON válido (cortes, errores HTTP)
    if command -v jq >/dev/null 2>&1; then
        jq -e . "$tmp/$slug.json" >/dev/null 2>&1 || continue
    fi
    [ $first -eq 1 ] || printf ','
    first=0
    printf '"%s":' "$slug"
    cat "$tmp/$slug.json"
done
printf '}'
