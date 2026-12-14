# Fútbol

Panel flotante con los marcadores de las competiciones importantes, detalle
interactivo de cada partido, tablas de posiciones y una animación de
bienvenida cuando Perú juega ese día.

Se ejecuta como una configuración independiente de Quickshell:

```sh
qs -c futbol
```

## Uso

- `Super+F`: abre o cierra el panel. (`Super` es la tecla Windows/Meta).
- `Esc` o clic fuera del panel: lo cierra.
- Pestañas: **Todo**, **En vivo**, **Clubes**, **Selecciones**, **Tablas**, **Equipos**.
- Clic en un partido: abre el detalle.
- **Ver fechas ›** en la cabecera de cada competición (y en **Tablas**):
  entra a esa liga y muestra **todas las fechas que vienen hasta el final
  de la temporada**, agrupadas por jornada. Desde ahí también se puede
  abrir cualquier partido y marcar su recordatorio.
- Campanita 🔔 junto a cada partido por jugar (y botón en el detalle):
  **recordatorio a tu elección** — solo los partidos que marques avisan
  con una notificación **15 minutos antes**. Se guardan en
  `~/.cache/quickshell/by-shell/futbol/futbol-reminders.json`.

### Detalle del partido

- Cabecera con equipos, escudos, marcador y estado (hora, en vivo o final).
- **Probabilidad** de victoria / empate / derrota, calculada a partir de las
  cuotas 1X2.
- **Dónde verlo**: cadenas de TV agrupadas por país (ESPN, Disney+, DSports,
  TNT, TUDN, TV Azteca, L1 Max, etc.), con cadenas habituales de referencia
  cuando la fuente no tiene el dato.
- Pestañas internas:
  - **Resumen**: estadísticas generales y últimos eventos.
  - **Estadísticas**: posesión, tiros, córners, tarjetas, etc. y el **DT** de
    cada equipo.
  - **Alineaciones**: once inicial, suplentes y DT.
  - **Bajas**: lesionados, suspendidos y duda, con motivo y fecha estimada de
    regreso.
  - **Plantillas**: plantilla completa de cada equipo, agrupada por posición.
  - **Noticias**: noticias relacionadas del partido (ESPN en español).
  - **Goles**: lista de goles y eventos del partido.
- Animación **¡GOOOL!** solo dentro del detalle, al detectar un nuevo gol.

### Temas por competición

Todo el panel se ambienta según la competición (mapa en `Data.qml`
→ `compThemes`): colores de marca, logo oficial de ESPN e imagen de
fondo. Champions va en azul marino con estrellas y la imagen oficial
de la UEFA (`og-matches.jpg`, descargada a
`~/.cache/quickshell/by-shell/futbol/comp/`); Premier League en morado
con acento verde neón; LaLiga en rojo/naranja; Serie A en azul/teal;
Bundesliga en rojo; Ligue 1 en azul/amarillo; Liga 1 Perú en rojo y
blanco, etc. El tema se ve en los encabezados de la lista principal,
en el hero de **Ver fechas** (ficha de la liga), en el detalle del
partido (tarjeta del marcador y pestañas) y en el chip activo de
**Tablas**. Las fotos de fondo salen de Wikimedia Commons (con
crédito) salvo Champions, que usa la imagen oficial de UEFA.

### Sección Equipos

Pestaña **Equipos** con dos subsecciones:

- **Clubes**: todos los equipos de las ligas del panel (173), agrupados por
  competición, con escudo, apodo, abreviatura y franja de su color.
- **Países**: las 207 selecciones divididas por confederación
  (CONMEBOL, UEFA, CONCACAF, AFC, CAF, OFC).

Hay buscador por nombre. Al abrir un equipo se muestra su ficha ambientada
en sus colores (degradado, escudo grande y franjas), con pestañas:

- **Resumen**: **estadio con foto** (Wikipedia/Wikimedia Commons, con
  crédito), apodo, récord, posición, entrenador actual, colores del equipo,
  **frase** del equipo y **cántico** con botón **▶ Escuchar**. El audio es
  **real** si aportas el MP3/URL (ver abajo); si no, voz sintetizada
  (`espeak-ng`) como respaldo.

  Cánticos reales (audio de verdad, reproducido con mpv/ffplay):
  0. **Desde la misma ficha**: la tarjeta del cántico tiene un campo 🔗
     para pegar un link de **YouTube** (o MP3/OGG) y **Guardar link**
     (con ✕ Quitar para borrarlo). Se guarda en `canticos/urls.json`;
     la primera vez se descarga el audio (`yt-dlp` para YouTube) y
     queda en caché. Así cada equipo puede tener su propio link.
  1. Copia tu archivo a `canticos/<slug>_<id>.mp3` (p. ej.
     `fifa.worldq.conmebol_211.mp3` para Perú, `eng.1_360.mp3` para el
     Manchester United), o
  2. Agrega el enlace a mano en `canticos/urls.json` con clave por
     nombre/id: `{"Perú": "https://.../cantico.mp3"}`.
     Detalle completo en `canticos/README.txt`.
- **Plantilla**: jugadores actuales por posición.
- **Noticias**: noticias del equipo en ESPN.
- **Partidos**: últimos resultados y próximos partidos (con campanita de
  recordatorio); clic abre el detalle del partido.
- **Historia**: entrenadores históricos, jugadores históricos y goleadores
  destacados de la temporada.

## Arranque automático

`~/.config/autostart/futbol.desktop` inicia el shell al entrar en la sesión.
El panel queda oculto hasta que se pulsa el atajo.

## Comandos útiles

```sh
qs -c futbol ipc call futbol toggle     # abrir/cerrar
qs -c futbol ipc call futbol open
qs -c futbol ipc call futbol close
qs -c futbol ipc call futbol refresh    # actualizar ya
qs -c futbol ipc call futbol intro      # previsualizar la animación de Perú
qs -c futbol ipc call futbol tab tablas # ir a la pestaña de tablas
qs -c futbol ipc call futbol league eng.1    # entrar a una liga (todas sus fechas)
qs -c futbol ipc call futbol tab equipos     # sección Equipos (clubes/países)
qs -c futbol ipc call futbol team eng.1 360  # ficha de un equipo (slug + id ESPN)
qs -c futbol ipc call futbol remind 401915284 # marcar/quitar recordatorio (15 min)
qs -c futbol ipc call futbol reminderTest    # notificación de prueba
qs -c futbol ipc call futbol detailId 401936434  # abrir un partido por ID
qs -c futbol ipc call futbol detailTab stats     # stats|once|bajas|plantillas|noticias|goles
qs -c futbol ipc call futbol testGoal   # probar la animación de gol
qs -c futbol ipc call futbol state      # ver estado del panel
```

## Datos

Se combinan dos fuentes:

- **ESPN** (`site.api.espn.com`): marcadores, estadísticas, alineaciones,
  eventos, noticias y plantillas.
  ```
  https://site.api.espn.com/apis/site/v2/sports/soccer/<liga>/scoreboard
  ```
  `scripts/fetch.sh` descarga todas las competiciones en paralelo y las une en
  un solo JSON. Las ligas se definen en `Data.qml` (`leagues`).

- **365Scores** (`webws.365scores.com`): cuotas 1X2, TV multi-país, DT y bajas.
  Se usa `userCountryId=112` (Perú) y `langId=14` para español.

Ligas incluidas: Champions League, Premier League, LaLiga, Serie A, Bundesliga,
Ligue 1, Europa League, **Liga 1 Perú**, Eliminatorias CONMEBOL y UEFA, Nations
League y amistosos internacionales.

Solo se muestran partidos en vivo, resultados de las últimas 36 horas y
partidos de los próximos 30 días, así no aparecen finales de torneos viejos.

## Refresco

- Panel: cada 30 segundos si hay algún partido en vivo, si no cada 5 minutos.
- Detalle: cada 20 segundos en vivo, si no cada 60 segundos.
- Tablas: cada 5 minutos.
- Vista de liga y recordatorios: al entrar / cada 20 s si hay marcados.

## Pantallas

En Plasma/KWin el panel se abre en la pantalla activa (la que sigue al cursor,
según la preferencia de KDE). Si no se puede consultar KWin, usa la primera
pantalla. La animación de Perú se muestra en todos los monitores.

## Archivos

```
shell.qml              entrada de Quickshell y comandos IPC
Data.qml               descarga y normaliza los partidos
Panel.qml              panel flotante y pestañas
MatchDetail.qml        detalle del partido
StandingsView.qml      tablas de posiciones
LeagueView.qml         todas las fechas de una liga hasta fin de temporada
TeamsView.qml          lista de equipos: clubes y países por confederación
TeamView.qml           ficha de equipo (colores, estadio con foto, cántico, plantilla, noticias, partidos, historia)
Reminders.qml          recordatorios 15 min antes (a elección del usuario)
Intro.qml              animación de "hoy juega Perú"
scripts/fetch.sh       descarga de las ligas (ESPN)
scripts/detail.py      detalle ESPN + 365Scores (stats, DT, bajas, TV, cuotas, noticias)
scripts/standings.py   tablas de posiciones (365Scores)
scripts/league.py      calendario completo de una competición (365Scores paginado / ESPN)
scripts/teams.py       todos los clubes y selecciones por confederación (ESPN)
scripts/team.py        ficha de equipo: estadio+foto (Wikipedia), plantilla, noticias, partidos, históricos, frase/cántico
scripts/roster.py      plantillas completas (ESPN)
```

En KDE el atajo es `Super+F`; como Krohnkite usaba esa combinación para
"flotar ventana", se movió a `Super+Alt+F`. En niri u otro compositor habría que
añadir el bind correspondiente, por ejemplo:

```kdl
Mod+F { spawn "qs" "-c" "futbol" "ipc" "call" "futbol" "toggle"; }
```
