#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/Nightwatch.app
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Info.plist "$app/Contents/"
python3 prepare.py "$@"
swiftc -O main.swift build/Geometry.swift -o "$app/Contents/MacOS/Nightwatch"
codesign --force -s - "$app"
"$app/Contents/MacOS/Nightwatch" --test
