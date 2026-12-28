#!/bin/zsh
# Checks the real app with test windows. Takes over window focus while running, so it waits until nobody is using the Mac.
# Set VARIANT=A or B to check an A/B test build.
# Run scripts/build.sh --test-apps first. Usage: verify.sh [main|excluded|idle ...]
cd "${0:h}/.."
base='"lightIntensity":0.5,"darkIntensity":0.5,"fadeDuration":0.25'
name="Focusee${VARIANT:+ $VARIANT}"
exe="$PWD/build/$name.app/Contents/MacOS/$name"
[[ -z $VARIANT ]] || export FOCUS_ID=com.indiehacked.focusee.${VARIANT:l}
if pgrep -f "$exe" >/dev/null; then echo "Quit Focusee first."; exit 2; fi
failed=0
start() {
  open -n -g "build/$name.app" --args --test-settings "$1" $2; sleep 1
  p=$(pgrep -f "$exe" | head -1)
  [[ -n $p ]] || { echo "Focusee did not start"; exit 2 }
}
stop() { kill $p; sleep 0.3 }
[[ $# -eq 0 ]] && set -- main excluded idle
for c in "$@"; do
  echo "== $c"
  case $c in
    main) start "{$base}" --assume-input; build/Probe main build/TestA.app build/TestB.app || failed=$?; stop;;
    excluded) start "{$base,\"excludedApps\":[{\"bundleID\":\"local.focus.testA\",\"name\":\"TestA\"}]}"
              build/Probe excluded build/TestA.app build/TestB.app || failed=$?; stop;;
    idle) for s in "{$base}" "{$base,\"isEnabled\":false}"; do
            start "$s"; sleep 4; a=$(ps -o time= -p $p); sleep 15
            echo "$s\n  cpu time $a -> $(ps -o time= -p $p) over 15 s, $(footprint -p $p | grep -m1 -o 'Footprint: [^(]*')"; stop
          done;;
  esac
done
pkill -f "$PWD/build/Test[AB].app/Contents/MacOS"
exit $failed
