#!/bin/bash
# Prova della funzione pubblicata: rifiuta un'offerta non prevista e firma quelle previste in modo
# verificabile con la chiave pubblica della .p8 (serve python con il pacchetto cryptography).
set -e
U=https://tmegnbbibjcipquzlxgc.supabase.co/functions/v1/firma-offerta-app
PY=${PY:-python3}
T=$(mktemp -d); trap 'rm -rf $T' EXIT
c=$(curl -s -o /dev/null -w '%{http_code}' -X POST $U -H 'Content-Type: application/json' \
  -d '{"bundleId":"com.Andrea-Piani.WalkieTalkie","productId":"ProAnnualWT","offerId":"altro"}')
[ "$c" = 403 ] || { echo "offerta non prevista: atteso 403, avuto $c"; exit 1; }
prova() {
  curl -sf -X POST $U -H 'Content-Type: application/json' \
    -d "{\"bundleId\":\"$1\",\"productId\":\"$2\",\"offerId\":\"$3\",\"appAccountToken\":\"\"}" > $T/r.json
  $PY "$(dirname "$0")/verifica_firma.py" $T/r.json "$1" "$2" "$3"
}
prova com.Andrea-Piani.WalkieTalkie ProAnnualWT talky_resta_50
prova andreapiani.openmaps Open_Maps_Pro_Yearly openmaps_resta_50
prova andreapiani.mappenauticheios seamapasannual seamaps_resta_50
prova com.Andrea-Piani.Ancora-Sicura securanchorannual anchoralarm_resta_50
prova Andrea-Piani.peakgps peakannuale peak_resta_50
prova andreapiani.dtector dTector_Pro_Yearly dtector_resta_50
prova com.andreapiani.etere com.andreapiani.etere.plan.yearly etere_resta_50
prova com.Andrea-Piani.Fontanelle fountainsannuale refill_resta_50
prova andreapiani.sosrescue andreapiani.sosrescue.pro.yearly sosrescue_resta_50
echo "firma-offerta-app: tutto a posto"
