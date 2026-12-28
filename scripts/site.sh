#!/bin/zsh
# Puts the landing page and the current DMG together in build/site, ready to upload to any static host.
set -e
cd "${0:h}/.."
dmg="build/Focus-${VERSION:-1.0}.dmg"
[[ -f $dmg ]] || { echo "Run scripts/dmg.sh first."; exit 1 }
rm -rf build/site && cp -R site build/site
cp "$dmg" build/site/Focus.dmg
echo "Built build/site"
