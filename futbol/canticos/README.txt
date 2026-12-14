Cánticos reales para los equipos
================================

Pon aquí el audio real de cada equipo y el botón "Escuchar cántico" lo
reproducirá con mpv/ffplay (sin voz de robot).

Opción 1 — archivo local (recomendado)
--------------------------------------
Copia tu MP3/OGG/WAV/M4A con el nombre del equipo, por ejemplo:

  eng.1_360.mp3                      Manchester United (Premier League)
  fifa.worldq.conmebol_211.mp3       Perú (Eliminatorias CONMEBOL)
  per.1_2685.mp3                     Universitario (Liga 1 Perú)

El formato es <slug>_<id ESPN>.mp3. Si no sabes el id, usa la opción 2
con el nombre del equipo.

Opción 2 — URL en urls.json
---------------------------
Edita urls.json con una entrada por equipo. Clave: el id, "<slug>_<id>"
o el nombre del equipo. Valor: la URL del audio.

  {
    "Perú": "https://ejemplo.org/peru.mp3",
    "360": "https://www.youtube.com/watch?v=XXXXXXXX",
    "esp.1_83": "https://ejemplo.org/barca.ogg"
  }

- Enlace directo a .mp3/.ogg/.wav/.m4a: se descarga una sola vez y se
  guarda en ~/.cache/quickshell/by-shell/futbol/canticos/
- Enlace de YouTube: se extrae el audio con yt-dlp (si está instalado)
  y se cachea igual; si falla, mpv intenta reproducirlo en streaming.
- Si MP3 no, la app vuelve a la voz sintetizada (espeak-ng).

Ten en cuenta los derechos de autor de las grabaciones que compartas:
úsalas para tu disfrute personal.
