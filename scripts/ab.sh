#!/bin/zsh
# Builds both versions for the A/B test: build/Focusee-A-VERSION.dmg and build/Focusee-B-VERSION.dmg
set -e
cd "${0:h}/.."
for v in A B; do VARIANT=$v scripts/dmg.sh; done
