#!/bin/bash
# Põe músicas de teste na pasta da app, como faria o cabo, e deixa a app correr sozinha.
set -euo pipefail
mkdir -p saida
xcodebuild -project Leitor.xcodeproj -scheme Leitor -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath s CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E 'error:|BUILD'
ID=$(xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if 'iPhone' in x['name']][-1])")
xcrun simctl boot "$ID" || true
xcrun simctl bootstatus "$ID" -b
mkdir -p s/Build/Products/Debug-iphonesimulator/Leitor.app/musicas
python3 teste/sons.py /tmp && mv "/tmp/Beta - Um.wav" "s/Build/Products/Debug-iphonesimulator/Leitor.app/musicas/Delta - Já Dentro.wav"
xcrun simctl install "$ID" s/Build/Products/Debug-iphonesimulator/Leitor.app
xcrun simctl launch "$ID" pt.tuga.leitor; sleep 12
xcrun simctl io "$ID" screenshot saida/1-vazio.png
xcrun simctl terminate "$ID" pt.tuga.leitor || true
DOC="$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents"
mkdir -p "$DOC"
python3 teste/sons.py "$DOC"
SIMCTL_CHILD_LEITOR_TESTE="$(cat teste/teste.js)" xcrun simctl launch "$ID" pt.tuga.leitor
sleep 13
xcrun simctl io "$ID" screenshot saida/2-ecra.png
sleep 14
xcrun simctl io "$ID" screenshot saida/2b-ecra.png
# Com a app em segundo plano, o motor tem de continuar a mudar de música.
xcrun simctl launch "$ID" com.apple.Preferences || true
sleep 25
xcrun simctl launch "$ID" pt.tuga.leitor; sleep 4
xcrun simctl io "$ID" screenshot saida/3-voltou.png
cp -R "$DOC/../Library/Caches/ecra" saida/ || true
ls -la saida/ecra || true
# Ecrã bloqueado, com música a tocar
open -a Simulator || true; sleep 6
for n in 4 5 6; do
  osascript -e 'tell application "Simulator" to activate' -e 'delay 1' -e 'tell application "System Events" to keystroke "l" using command down' || true
  sleep 5
  xcrun simctl io "$ID" screenshot saida/$n-bloqueado.png || true
done
cp "$DOC/teste.txt" saida/ || true
# Atualizações: uma boa, uma estragada, uma com um ficheiro trocado e uma que pede app nova
xcrun simctl terminate "$ID" pt.tuga.leitor || true
abre() { SIMCTL_CHILD_LEITOR_ATUALIZACOES="file:///tmp/atu/$1/" SIMCTL_CHILD_LEITOR_TESTE="await new Promise(r=>setTimeout(r,4000));return '$2 '+JSON.stringify(await webkit.messageHandlers.leitor.postMessage({c:'versao'}))+' marca='+(window.MARCA||0)+' linhas='+document.querySelectorAll('#main .row').length" xcrun simctl launch "$ID" pt.tuga.leitor; sleep "$3"; xcrun simctl io "$ID" screenshot "saida/atu-$2.png"; xcrun simctl terminate "$ID" pt.tuga.leitor; sleep 1; }
python3 teste/atualizacoes.py web /tmp/atu
abre boa 1-descarrega 12
abre boa 2-usa-a-boa 12
abre estragada 3-descarrega-estragada 12
abre estragada 4-volta-a-boa 34
abre estragada 5-continua-boa 12
abre trocada 6-recusa-trocada 12
abre ipa 7-pede-ipa 12
cp "$DOC/teste.txt" saida/atualizacoes.txt || true
# Dedo na barra de separadores e ecrã bloqueado
xcrun simctl terminate "$ID" pt.tuga.leitor || true
xcodebuild test -project Leitor.xcodeproj -scheme Leitor -configuration Debug -destination "id=$ID" -derivedDataPath s2 -resultBundlePath s2/r.xcresult CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E 'error:|BARRA|ATALHO|Test Case|TEST|failed' | tee saida/toque.txt || true
cp "$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents/teste.txt" saida/toque-registo.txt || true
xcrun xcresulttool export attachments --path s2/r.xcresult --output-path saida/toque || true
cat saida/teste.txt || true
