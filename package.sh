#!/bin/bash
# Crea i pacchetti distribuibili in dist/: Tamagochi.zip e Tamagochi.dmg
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
rm -rf dist
mkdir -p dist/dmg-root

# zip (conserva firma e attributi)
ditto -c -k --keepParent build/Tamagochi.app dist/Tamagochi.zip

# dmg con l'app e il collegamento ad Applicazioni
cp -R build/Tamagochi.app dist/dmg-root/
ln -s /Applications dist/dmg-root/Applications
hdiutil create -quiet -volname "Tamagochi" -srcfolder dist/dmg-root -ov -format UDZO dist/Tamagochi.dmg
rm -rf dist/dmg-root

echo "Pacchetti pronti in dist/:"
ls -lh dist
