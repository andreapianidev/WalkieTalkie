#!/bin/bash
# Tutte le prove che girano sul Mac senza telefono ne' emulatore, tre alla volta, piu' il controllo statico.
# Si lancia sul commit finale, prima di dire che una versione e' pronta. Esce con 1 se una fallisce.
#   scripts/prova-tutto.sh [cartella dei registri]
# Fuori da qui, perche' vogliono un apparecchio: due_iphone.sh, voce_da_iphone.sh, bande_iphone.sh, prova_guasti_iphone.sh, prova_ricevute_iphone.sh e le prova_*_android.sh.
cd "$(dirname "$0")/.." || exit 1
export OUT_PROVE=${1:-$(mktemp -d)}; mkdir -p "$OUT_PROVE"
una() {
  local nome=$1 inizio=$SECONDS esito
  case $nome in
    statico) python3 scripts/audit/statico.py > "$OUT_PROVE/$nome.log" 2>&1 ;;
    guida_bande|guida_schermate|onboarding|stanza_guidata|mac)
      bash "scripts/prove/prova_$nome.sh" "$OUT_PROVE/$nome" > "$OUT_PROVE/$nome.log" 2>&1 ;;
    porte_chiuse) ANDROID=no bash scripts/prove/prova_porte_chiuse.sh > "$OUT_PROVE/$nome.log" 2>&1 ;;
    *) bash "scripts/prove/prova_$nome.sh" > "$OUT_PROVE/$nome.log" 2>&1 ;;
  esac
  esito=$?
  # Alcune scrivono "NO" senza cambiare il codice d'uscita.
  grep -qE '^(NO|KO) ' "$OUT_PROVE/$nome.log" && esito=1
  [ $esito = 0 ] && echo "OK   $nome ($((SECONDS - inizio)) s)" || echo "NO   $nome ($((SECONDS - inizio)) s): $OUT_PROVE/$nome.log"
}
export -f una
printf '%s\n' statico guasti ricevute apertura_paywall chiave_stanze guida guida_bande guida_schermate kiwi_muto microfono numeri_storti \
  onboarding passaggio_breve porte_chiuse prima_stazione stanza_guidata streamtap tentativi ultima_voce altoparlante_polso voce_polso voce_registrata \
  voce_stanze mac mac_lungo finestra_android | xargs -P 3 -I{} bash -c 'una {}' | tee "$OUT_PROVE/esito.txt"
ok=$(grep -c '^OK' "$OUT_PROVE/esito.txt"); no=$(grep -c '^NO' "$OUT_PROVE/esito.txt")
echo "$ok passate, $no fallite, saltate perche' vogliono un apparecchio o durano troppo: android, iphone, watch, simulatore, avvii_mac (vuole la Release), radio_suonano, trova_voci, lingue"
[ "$no" = 0 ]
