#!/bin/bash
# Continuar no outro aparelho: a página e a app nativa contra um ponto de encontro local.
set -uo pipefail
mkdir -p saida
xcodebuild -project Leitor.xcodeproj -scheme Leitor -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath s CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E 'error:|BUILD' | tee saida/passa-compila.txt
ID=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if 'iPhone' in x['name']][-1])")
xcrun simctl boot "$ID" || true; xcrun simctl bootstatus "$ID" -b > /dev/null
xcrun simctl install "$ID" s/Build/Products/Debug-iphonesimulator/Leitor.app
DOC="$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents"; mkdir -p "$DOC"
# Uma só, comprida, para não acabar a meio do teste
python3 -c "import wave,sys,math,struct;w=wave.open(sys.argv[1],'wb');w.setparams((1,2,8000,0,'NONE',''));w.writeframes(b''.join(struct.pack('<h',int(3000*math.sin(i/9))) for i in range(8000*600)))" "$DOC/Longa.wav"
( node teste/passa.mjs "$ID" 2>&1 | tee saida/passa.txt ) &
sleep 1
# Primeiro liga-se na página; depois a página esquece o código e só a app nativa o tem.
SIMCTL_CHILD_LEITOR_TESTE="const d=s=>new Promise(r=>setTimeout(r,s*1000)),c=(a,x)=>{const b=document.createElement('button');b.dataset.a=a;Object.assign(b.dataset,x||{});document.body.append(b);b.click();b.remove()};await d(9);c('go',{n:'set',root:1});await d(1);const i=document.querySelector('#psI');i.value='local-47990.S0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0s';document.querySelector('[data-a=ps-liga]').click();await d(3);const t=document.querySelector('#pss').innerText;c('go',{n:'songs',root:1});await d(1);localStorage.removeItem('leitor-ps');return JSON.stringify([isSecureContext,!!crypto.subtle,t])" xcrun simctl launch "$ID" pt.tuga.leitor
sleep 24; xcrun simctl terminate "$ID" pt.tuga.leitor; sleep 1
SIMCTL_CHILD_LEITOR_TESTE="const d=s=>new Promise(r=>setTimeout(r,s*1000)),c=(a,x)=>{const b=document.createElement('button');b.dataset.a=a;Object.assign(b.dataset,x||{});document.body.append(b);b.click();b.remove()};await d(6);c('go',{n:'set',root:1});await d(1);const t=document.querySelector('#pss').innerText;c('go',{n:'songs',root:1});await d(1);document.querySelector('.row').click();await d(3);return t" xcrun simctl launch "$ID" pt.tuga.leitor
wait; cat "$DOC/teste.txt" | tee saida/passa-pagina.txt
