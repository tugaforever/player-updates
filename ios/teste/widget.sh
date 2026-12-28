#!/bin/bash
# O widget no ecrã principal, com a app assinada localmente.
set -uo pipefail
mkdir -p saida
xcrun simctl list runtimes | tee saida/versoes.txt
# A versão mais antiga do iOS 26 que o computador tiver
ID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys,re
d=json.load(sys.stdin)['devices'];v={k:tuple(map(int,re.findall(r'\d+',k.split('iOS')[1]))) for k in d if 'iOS' in k and any('iPhone' in x['name'] for x in d[k])}
k=min((k for k in v if v[k]>=(26,0)),key=v.get);print([x['udid'] for x in d[k] if 'iPhone' in x['name']][-1]);print(k,file=sys.stderr)" 2>>saida/versoes.txt)
xcrun simctl boot "$ID" || true
xcrun simctl bootstatus "$ID" -b
X=(-project Leitor.xcodeproj -scheme Leitor -configuration Debug -destination "id=$ID" -derivedDataPath s2 CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES)
xcodebuild build-for-testing "${X[@]}" 2>&1 | grep -E 'error:|TEST BUILD'
APP=s2/Build/Products/Debug-iphonesimulator/Leitor.app
codesign -dv --entitlements - "$APP" 2>&1 | tail -20
xcrun simctl install "$ID" "$APP"
xcrun simctl launch "$ID" pt.tuga.leitor; sleep 6; xcrun simctl terminate "$ID" pt.tuga.leitor
DOC="$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents"
python3 teste/sons.py "$DOC"
xcrun simctl launch "$ID" pt.tuga.leitor; sleep 15; xcrun simctl terminate "$ID" pt.tuga.leitor
( for i in $(seq 110); do sleep 5; curl -s -m 2 http://127.0.0.1:47616/ | python3 -c "import json,sys,time;d=json.load(sys.stdin);print(time.strftime('%X'),d['titulo'],'|',d['artista'],'|',d['toca'],len(d.get('capa') or ''))" 2>&1 | tail -1 >> saida/widget-dados.txt; done ) &
xcodebuild test-without-building "${X[@]}" -only-testing:Toque/Toque/testWidget -resultBundlePath s2/w.xcresult 2>&1 | grep -E 'error:|WIDGET|Test Case|TEST|failed' | tee saida/widget.txt
cp "$DOC/teste.txt" saida/widget-registo.txt || true
xcrun simctl spawn "$ID" log show --last 9m --info --style compact --predicate '(process CONTAINS "PlayerWidget") OR (eventMessage CONTAINS "leitor.widget")' 2>/dev/null | cut -c1-400 | grep -E 'leitor|PlayerWidget' | tail -500 > saida/widget-sistema.txt
xcrun xcresulttool export attachments --path s2/w.xcresult --output-path saida/widget || true
mkdir -p saida/falhas; cp ~/Library/Logs/DiagnosticReports/*{Leitor,PlayerWidget}* saida/falhas/ 2>/dev/null || true
