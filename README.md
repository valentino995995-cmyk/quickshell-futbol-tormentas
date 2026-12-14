# Quickshell — fútbol y detector de tormentas

Configs de [Quickshell](https://quickshell.outfoxxed.me/) guardadas en `~/.config/quickshell/`:

- **`futbol/`** — Panel de fútbol: ligas, tabla de posiciones, detalle de partidos y equipos.
- **`tormentas/`** — Detector de tormentas: alertas de lluvia/truenos y alarma sonora.

> La carpeta `bar/` existe en la máquina local pero está excluida de este repo (ver `.gitignore`).

## Instalación

Requiere [Quickshell](https://quickshell.outfoxxed.me/) (`sudo pacman -S quickshell` en Arch/CachyOS).

```bash
# Clonar
git clone https://github.com/valentino995995-cmyk/quickshell-futbol-tormentas.git
cd quickshell-futbol-tormentas

# Copiar las configs a su lugar (o clonar directo ahí)
mkdir -p ~/.config/quickshell
cp -r futbol tormentas ~/.config/quickshell/
```

> Este repo es **privado**: el `git clone` necesita estar logueado en GitHub
> con una cuenta con acceso (o usar una clave SSH / token).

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
