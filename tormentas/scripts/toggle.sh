#!/usr/bin/env bash
# Win+P: SOLO mostrar (si no corre, lo inicia el servicio systemd). Ocultar: boton en la tarjeta.
if qs -c tormentas ipc call tormentas showcard >/dev/null 2>&1; then
  exit 0
fi
systemctl --user start tormentas.service >/dev/null 2>&1 &
