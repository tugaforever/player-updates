#!/bin/bash
# Só a Siri/Atalhos, com a app assinada localmente, para ver se as ações correm com a app fechada.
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
xcodebuild test-without-building "${X[@]}" -only-testing:Toque/Toque/testAtalhos -only-testing:Toque/Toque/testAcao -resultBundlePath s2/r.xcresult 2>&1 | grep -E 'error:|ATALHO|Test Case|TEST|failed' | tee saida/toque.txt
xcrun simctl spawn "$ID" log show --last 4m --info --debug --style compact --predicate '(subsystem CONTAINS "shortcuts") OR (subsystem CONTAINS "appintents") OR (subsystem CONTAINS "AppIntents") OR (subsystem CONTAINS "linkd") OR (process == "linkd") OR (process == "siriactionsd") OR (process == "BackgroundShortcutRunner") OR (category CONTAINS "Intent") OR (process == "assertiond" AND eventMessage CONTAINS "leitor") OR (process == "runningboardd" AND eventMessage CONTAINS "leitor")' 2>/dev/null | cut -c1-900 > saida/sistema.txt
gzip -9 saida/sistema.txt
cp "$(xcrun simctl get_app_container "$ID" pt.tuga.leitor data)/Documents/teste.txt" saida/toque-registo.txt || true
xcrun xcresulttool export attachments --path s2/r.xcresult --output-path saida/toque || true
