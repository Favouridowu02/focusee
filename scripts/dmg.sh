#!/bin/zsh
# Builds the universal app and packs it into build/Focusee-VERSION.dmg.
# For public downloads set SIGN_IDENTITY ("Developer ID Application: ...") and NOTARY_PROFILE, a profile
# saved with `xcrun notarytool store-credentials`. Notarizing needs full Xcode.
set -e
cd "${0:h}/.."
export VERSION=${VERSION:-1.1} SIGN_IDENTITY=${SIGN_IDENTITY:--}
name="Focusee${VARIANT:+ $VARIANT}"
dmg="build/Focusee${VARIANT:+-$VARIANT}-$VERSION.dmg"
if [[ -n $NOTARY_PROFILE && $SIGN_IDENTITY == "-" ]]; then echo "NOTARY_PROFILE needs SIGN_IDENTITY"; exit 1; fi

scripts/build.sh --universal
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "build/$name.app" "$staging/$name.app"
ln -s /Applications "$staging/Applications"
hdiutil create -volname "$name" -srcfolder "$staging" -fs HFS+ -format UDZO -ov "$dmg"

if [[ $SIGN_IDENTITY != "-" ]]; then codesign --force --timestamp -s "$SIGN_IDENTITY" "$dmg"; fi
if [[ -n $NOTARY_PROFILE ]]; then
  xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
fi
echo "Built $dmg"
