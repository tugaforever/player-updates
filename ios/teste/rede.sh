#!/bin/bash
# O iPhone do simulador à escuta e o PC (o mesmo sinc.js da app para Windows) a ligar-se a ele.
set -uo pipefail
mkdir -p saida
xcodebuild -project Leitor.xcodeproj -scheme Leitor -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath s CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E 'error:|BUILD'
ID=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if 'iPhone' in x['name']][-1])")
xcrun simctl boot "$ID" || true; xcrun simctl bootstatus "$ID" -b > /dev/null
xcrun simctl install "$ID" s/Build/Products/Debug-iphonesimulator/Leitor.app
DOC="$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents"; mkdir -p "$DOC"; python3 teste/sons.py "$DOC"
python3 -c "import wave,os,sys;w=wave.open(sys.argv[1],'wb');w.setparams((2,3,44100,0,'NONE',''));w.writeframes(os.urandom(6*44100)*220)" "$DOC/Grande ção.wav"
SIMCTL_CHILD_LEITOR_TESTE="const h=webkit.messageHandlers.leitor;await new Promise(r=>setTimeout(r,9000));await h.postMessage({c:'redecodigo'});await new Promise(r=>setTimeout(r,1500));document.querySelector('[data-n=set]')?.click();return JSON.stringify(await h.postMessage({c:'rede'}))" xcrun simctl launch "$ID" pt.tuga.leitor
sleep 30; cp "$DOC/teste.txt" saida/rede-codigo.txt; xcrun simctl io "$ID" screenshot saida/rede-1.png
node teste/rede.js "$(cat "$DOC/teste.txt")" "$DOC" 2>&1 | tee saida/rede.txt
xcrun simctl io "$ID" screenshot saida/rede-2.png
