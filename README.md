# Quickshell — fútbol y detector de tormentas

Configs de [Quickshell](https://quickshell.outfoxxed.me/) guardadas en `~/.config/quickshell/`:

- **`futbol/`** — Panel de fútbol: ligas, tabla de posiciones, detalle de partidos y equipos.
- **`tormentas/`** — Detector de tormentas: alertas de lluvia/truenos y alarma sonora.

> La carpeta `bar/` existe en la máquina local pero está excluida de este repo (ver `.gitignore`).

## Uso

```bash
qs -c futbol    # lanzar el panel de fútbol
qs -c tormentas # lanzar el detector de tormentas
```

## Backup / actualización

```bash
cd ~/.config/quickshell
git add futbol tormentas
git commit -m "descripcion del cambio"
git push
```
