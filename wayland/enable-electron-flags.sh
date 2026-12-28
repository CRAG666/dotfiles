#!/bin/bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FLAGS="$SCRIPT_DIR/electron-flags.conf"

mkdir -p ~/.config
for app in electron chromium chrome brave brave-origin microsoft-edge-stable; do
    ln -vsfn "$FLAGS" ~/.config/${app}-flags.conf
done
ln -vsfn "$FLAGS" ~/.config/vivaldi-stable.conf
