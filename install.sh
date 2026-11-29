#!/bin/bash
# Compila, copia Tamagochi in /Applications e lo avvia.
# All'avvio l'app si registra da sola tra gli elementi di login.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
pkill -x Tamagochi 2>/dev/null || true
sleep 1
rm -rf /Applications/Tamagochi.app
cp -R build/Tamagochi.app /Applications/Tamagochi.app
open /Applications/Tamagochi.app
echo "Installato in /Applications/Tamagochi.app"
