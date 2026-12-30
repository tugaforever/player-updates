#!/bin/bash
# Uma capa em GIF tem de dar um vídeo que mexe no ecrã bloqueado.
set -uo pipefail
mkdir -p saida
xcodebuild -project Leitor.xcodeproj -scheme Leitor -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath s CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E 'error:|BUILD' | tee saida/compila.txt
ID=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if 'iPhone' in x['name']][-1])")
xcrun simctl boot "$ID" || true; xcrun simctl bootstatus "$ID" -b > /dev/null
xcrun simctl install "$ID" s/Build/Products/Debug-iphonesimulator/Leitor.app
DOC="$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents"; mkdir -p "$DOC"; python3 teste/sons.py "$DOC"
G=$(base64 < teste/capa.gif | tr -d '\n'); J=$(base64 < teste/capa.jpg | tr -d '\n')
SIMCTL_CHILD_LEITOR_TESTE="const h=webkit.messageHandlers.leitor,p=o=>h.postMessage(o),d=s=>new Promise(r=>setTimeout(r,s*1000));await d(8);const id='itestegif',a=await p({c:'faltagif',ids:[id]});await p({c:'capa',id,b:'$J'});await p({c:'fila',v:900,i:0,tocar:true,t:0,manter:false,itens:[{id:'x',f:'Beta - Três & cia.wav',ti:'GIF',ar:'Teste',al:'A',c:id,vd:'',g:1,j:false}]});await d(4);const t=Date.now();await p({c:'capagif',id,b:'$G'});await d(35);const s=await p({c:'sistema'});return JSON.stringify([a,await p({c:'faltagif',ids:[id]}),s.feitos,s.falhas,s.erro,s.fotos,s.videos,s.chaves])" xcrun simctl launch "$ID" pt.tuga.leitor
sleep 58; cp "$DOC/teste.txt" saida/gif.txt
open -a Simulator || true; sleep 5
osascript -e 'tell application "Simulator" to activate' -e 'delay 1' -e 'tell application "System Events" to keystroke "l" using command down' || true
for n in 1 2 3 4; do sleep 2; xcrun simctl io "$ID" screenshot saida/gif-$n.png || true; done
ls -la "$DOC/../Library/Caches/ecra" | tee -a saida/gif.txt
cp "$DOC/../Library/Caches/ecra/"*-g.* saida/ || true
