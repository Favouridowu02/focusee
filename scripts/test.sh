#!/bin/zsh
# Runs the unit tests. With only the Command Line Tools installed, Swift Testing has to be pointed to.
cd "${0:h}/.."
dev=$(xcode-select -p)
flags=()
if [[ $dev == */CommandLineTools ]]; then
  fw="$dev/Library/Developer/Frameworks"; lib="$dev/Library/Developer/usr/lib"
  flags=(-Xswiftc -F -Xswiftc "$fw" -Xlinker -F -Xlinker "$fw" -Xlinker -rpath -Xlinker "$fw" -Xlinker -rpath -Xlinker "$lib")
fi
exec swift test --scratch-path .build/tests $flags "$@"
