#!/bin/zsh
# Builds build/Focusee.app. Options: --universal (Apple silicon and Intel), --test-apps (for verify.sh)
# VARIANT=A or B builds "Focusee A.app" or "Focusee B.app" for the A/B test instead (see docs/ab-test.md)
# Environment: SIGN_IDENTITY (default "-", ad hoc), VERSION (default 1.1)
set -e
cd "${0:h}/.."
id=com.indiehacked.focusee; version=${VERSION:-1.1}; identity=${SIGN_IDENTITY:--}
name=Focusee; variant=$VARIANT
if [[ -n $variant ]]; then name="Focusee $variant"; id=$id.${variant:l}; fi
mkdir -p build

if [[ " $* " == *" --universal "* ]]; then
  for arch in arm64 x86_64; do
    swift build -c release --product Focusee --triple $arch-apple-macosx14.0 --scratch-path .build/$arch
  done
  binary=build/Focusee-universal
  lipo -create .build/{arm64,x86_64}/release/Focusee -output $binary
else
  swift build -c release --product Focusee
  binary=.build/release/Focusee
fi

bundle() { # name, binary, identifier, menu bar only
  local app="build/$1.app"
  rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  cp "$2" "$app/Contents/MacOS/$1"
  cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$1</string>
<key>CFBundleExecutable</key><string>$1</string>
<key>CFBundleIdentifier</key><string>$3</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSUIElement</key><$4/>
${variant:+<key>FocusVariant</key><string>$variant</string>}
</dict></plist>
P
  [[ $1 == Focusee* ]] && cp Resources/AppIcon.icns "$app/Contents/Resources/"
  local stamp=(); [[ $identity == "-" ]] || stamp=(--timestamp) # notarizing requires a timestamp
  codesign --force --options runtime $stamp -s "$identity" "$app"
}
bundle "$name" $binary $id true

if [[ " $* " == *" --test-apps "* ]]; then
  swift build -c release --product TestWindows
  swift build -c release --product Probe
  bundle TestA .build/release/TestWindows local.focus.testA false
  bundle TestB .build/release/TestWindows local.focus.testB false
  cp .build/release/Probe build/Probe
fi
echo "Built build/$name.app"
