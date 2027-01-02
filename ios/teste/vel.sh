#!/bin/bash
# Velocidade, tom e repetir um pedaço, medidos contra o relógio.
set -uo pipefail
mkdir -p saida
xcodebuild -project Leitor.xcodeproj -scheme Leitor -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath s CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E 'error:|BUILD' | tee saida/compila.txt
ID=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if 'iPhone' in x['name']][-1])")
xcrun simctl boot "$ID" || true; xcrun simctl bootstatus "$ID" -b > /dev/null
xcrun simctl install "$ID" s/Build/Products/Debug-iphonesimulator/Leitor.app
DOC="$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents"; mkdir -p "$DOC"; python3 teste/sons.py "$DOC"
SIMCTL_CHILD_LEITOR_TESTE="$(cat teste/vel.js)" xcrun simctl launch "$ID" pt.tuga.leitor
sleep 125; cp "$DOC/teste.txt" saida/vel.txt; cat saida/vel.txt
xcrun simctl io "$ID" screenshot saida/vel.png
