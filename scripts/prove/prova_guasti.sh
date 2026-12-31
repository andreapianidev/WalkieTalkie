#!/bin/bash
# Che cosa Talky racconta come guasto e che cosa no, poi che ogni guasto abbia davvero un punto che lo segnala:
# fino alla 4.7.2 la funzione c'era e non la chiamava nessuno.
cd "$(dirname "$0")/../.." || exit 1
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
cp scripts/prove/guasti_prove.swift "$dir/main.swift"
swiftc -o "$dir/prova" "$dir/main.swift" Shared/WidgetLink/Faults.swift Shared/RealRadio/SoundBands.swift || exit 1
"$dir/prova"; esito=$?
android=Android/app/src/main/java/com/immaginet/talky
for caso in $(sed -nE 's/^ *case ([a-zA-Z]+) = "fault_.*/\1/p' Shared/WidgetLink/Faults.swift); do
  grep -rqE "report\(\.$caso\b" WalkieTalkie Shared TalkyWatch --include='*.swift' && echo "OK  iPhone $caso" || { echo "NO  iPhone $caso: nessuno lo segnala"; esito=1; }
done
for caso in $(sed -nE 's/^ *([A-Z_]+)\("fault_.*/\1/p' $android/firebase/Faults.kt); do
  grep -rqE "Fault\.$caso\b" $android --include='*.kt' && echo "OK  Android $caso" || { echo "NO  Android $caso: nessuno lo segnala"; esito=1; }
done
grep -q 'Faults.shared.deliver' WalkieTalkie/WalkieTalkieApp.swift && echo "OK  iPhone collegato a Firebase" || { echo "NO  iPhone non collegato a Firebase"; esito=1; }
grep -q 'Faults.shared.deliver' macTalky/macTalkyApp.swift && echo "OK  Mac collegato a Firebase" || { echo "NO  Mac non collegato a Firebase"; esito=1; }
grep -q 'WristKey.fault:' TalkyWatch/PhoneLink.swift && grep -rq 'didReceiveUserInfo' WalkieTalkie --include=WristLink.swift && echo "OK  Watch collegato all'iPhone" || { echo "NO  i guasti del Watch si perdono"; esito=1; }
grep -q 'Faults.start' $android/firebase/FirebaseManager.kt && echo "OK  Android collegato a Firebase" || { echo "NO  Android non collegato a Firebase"; esito=1; }
exit $esito
