# Parole chiave App Store di Talky, 20 dicembre 2026 (versione 4.3.1)

Applicate il 20/12/2026 alle versioni 4.3.1 iOS e Mac su App Store Connect (in preparazione,
escono con l'approvazione). Testi scelti da Claude, non confermati da Andrea parola per parola.
Da rimisurare dopo il **10 gennaio 2027** (tre settimane dall'uscita) con:

```bash
cd docs/aso-2026-12
python3 ../../scripts/audit/posizioni.py us "walkie talkie" "walkie talkie app" "walkie talkie offline" \
  "walkie talkie no wifi" "walkie talkie wifi" "online walkie talkie" "walkie talkie cruise" \
  "cb radio trucker" "two way radio" "bluetooth walkie talkie" "push to talk" "ptt walkie talkie" \
  "walkie talkie camping" "walkie talkie hiking" "walkie talkie for kids" "walkie talkie family" \
  "cb radio" "ham radio" "intercom"
```

e confrontare con `posizioni-us-2026-12-20.json` (e gb, au, ca). Le posizioni vengono dall'API
pubblica `itunes.apple.com/search` (limit 200, una richiesta ogni 3 secondi): sono indicative,
`null` vuol dire oltre la 200esima o assente.

## Il punto di partenza

- Impressioni in ricerca da 32.715 a 18.163 a settimana in 5 settimane (14/11-18/12), USA da 15.600
  a 6.400. Download fermi a circa 750 a settimana, conversione da 2,2 a 3,5 ogni 100 impressioni.
  L'83% dei download viene dalla ricerca.
- Nome en-US "Talky: Walkie Talkie, CB Radio", sottotitolo "Ham, shortwave & SDR scanner". Le parole
  di nome e sottotitolo (talky, walkie, talkie, cb, radio, ham, shortwave, sdr, scanner) Apple le
  indicizza gia': ripeterle nel campo parole chiave e' spreco.

## en-US e en-CA

| | Campo (caratteri) |
|---|---|
| Prima | `offline,push,talk,two,way,intercom,ptt,hf,poc,kiwisdr,27mhz,bluetooth,family,camping,hiking,kids` (96) |
| Dopo | `offline,bluetooth,wifi,online,two,way,push,talk,ptt,cruise,ship,trucker,family,kids,camping,hiking` (98) |

en-CA aveva `amateur` al posto di `kids`: ora e' uguale a en-US (il Canada cerca come gli USA).

Parola per parola. Posizioni USA misurate il 20/12/2026; volumi mensili da Google Keyword Planner US
(sono ricerche web, servono solo a confrontare le parole fra loro).

| Parola | Scelta | Perche' | Posizione oggi | Volume Google |
|---|---|---|---|---|
| offline | tenuta | Multipeer senza rete, e' la funzione principale | "walkie talkie offline" 16, "no wifi" 4 | 50-170 |
| bluetooth | tenuta | Multipeer usa anche Bluetooth | "bluetooth walkie talkie" 4, "walkie talkie bluetooth" 8 | 90 |
| wifi | **nuova** | "walkie talkie wifi" e' la ricerca di chi vuole parlare in casa o in ufficio; Talky va sulla stessa Wi-Fi | "walkie talkie wifi" 29 | 480 |
| online | **nuova** | le stanze private parlano via internet; copre anche "cb radio online" e "shortwave radio online" con le parole del nome e sottotitolo | "online walkie talkie" 23, "cb radio online" 36, "shortwave radio online" 29 | 390, 260, 1.300 |
| two, way | tenute | "two way radio" e' fra le prime posizioni | 5 | 140 |
| push, talk | tenute | e' cio' che l'app fa; la ricerca e' grande anche se oggi non entriamo nei 200 | "push to talk" assente | 880 |
| ptt | tenuta | 3 caratteri, "ptt walkie talkie" | 19 | 260 |
| cruise, ship | **nuove** | sulle navi da crociera il telefono non ha rete e le famiglie cercano un walkie talkie senza internet: e' l'uso esatto di Talky | "walkie talkie cruise" 48 senza la parola | 1.600 + 1.600 ("for cruise ship") |
| trucker | **nuova** | Talky ascolta dal vivo il CB 27 MHz dai ricevitori pubblici; "cb radio trucker" e' la ricerca piu' grossa sul CB | "cb radio trucker" 34 | 6.600 |
| family, kids | tenute | usi veri (famiglia in casa, bambini) | 24, 25 | 320 |
| camping, hiking | tenute | usi veri senza rete | 9, 8 | 260, 320 |
| intercom | **tolta** | non entriamo nei 200, i risultati sono citofoni e Sonos | assente | 110 ("walkie talkie intercom") |
| hf | **tolta** | quasi nessuno la cerca; "shortwave" e' gia' nel sottotitolo | "hf radio" 44 | basso |
| poc | **tolta** | sigla che nessuno cerca sull'App Store | n/d | basso |
| kiwisdr | **tolta** | nome di un prodotto di terzi, ricerca minima (pos. 9 su poche decine di ricerche); rischio 2.3.7 | 9 | minimo |
| 27mhz | **tolta** | ricerca minima, "cb" e' gia' nel nome | n/d | minimo |

Parole valutate e **non** usate:

- `police`, `scanner` per "police scanner" e "radio scanner": Talky ascolta solo onde corte e CB
  (KiwiSDR, 0-30 MHz), la polizia e' in VHF/UHF. Sarebbe una promessa che l'app non mantiene.
  "scanner" e' gia' nel sottotitolo per lo scan dei canali CB, che c'e' davvero (`live_scan`).
- `frs`, `gmrs`, `pmr`: servizi radio veri con apparecchi propri, Talky non ci parla.
- `fm`: "fm radio" e' enorme ma la prima pagina e' di myTuner, iHeart, TuneIn: con 2 caratteri non si
  entra, e serviva spazio per cruise e trucker.
- `friends`, `group`, `chat`: posizioni 36-57, volumi bassi negli USA (10-320); in en-GB e en-AU
  entra `chat`.
- `iphone`: "walkie talkie for iphone" ha volume, ma e' un marchio Apple nei metadati.
- Marchi di concorrenti (zello, voxer, motorola, midland, cobra, baofeng): mai, fanno rifiutare.

## en-GB e en-AU

| | Campo (caratteri) |
|---|---|
| Prima | `offline,push,talk,two,way,intercom,ptt,hf,poc,kiwisdr,27mhz,bluetooth,family,camping,hiking,amateur` (99) |
| Dopo | `offline,bluetooth,wifi,online,two,way,push,talk,ptt,cruise,ship,family,kids,camping,hiking,chat` (95) |

Stesso criterio di en-US. `trucker` resta solo nel Nord America (nel Regno Unito si dice lorry, e in
Australia il CB e' UHF a 477 MHz, che Talky non riceve). `amateur` tolta: "ham" e' gia' nel
sottotitolo e "amateur radio" negli USA e' 187esima. `chat` al posto di `trucker`.

Posizioni di partenza (GB / AU / CA): walkie talkie 20 / 12 / 6; walkie talkie offline 17 / 34 / 6;
two way radio 3 / 6 / 6; cb radio 21 / 73 / 26; bluetooth walkie talkie 8 / 5 / 7; walkie talkie
cruise 69 / 88 / 66; walkie talkie wifi 47 / 68 / 25; online walkie talkie 48 / 57 / 34.

## es-MX (anche lui conta negli USA)

L'App Store degli Stati Uniti indicizza i metadati en-US **e** es-MX. La scheda es-MX aveva gia'
parole inglesi (amateur, receiver, nearby); ora ha tolto le stesse sigle morte e aggiunto parole
inglesi che il campo en-US non ha piu' spazio per tenere.

| | Campo |
|---|---|
| Prima | `banda,civil,ciudadana,sin,internet,offline,escáner,ptt,hf,poc,kiwisdr,27mhz,amateur,receiver,nearby` |
| Dopo | `banda,civil,ciudadana,sin,internet,offline,escáner,ptt,amateur,receiver,nearby,chat,friends,group` (97) |

Scelta di Claude, non confermata da Andrea: le parole spagnole per il Messico restano tutte.

## Cosa resta fuori da questo giro

- **Sottotitolo e nome non toccati.** Il sottotitolo en-US "Ham, shortwave & SDR scanner" parla
  solo della parte ricevitore: chi cerca un walkie talkie senza internet non lo legge nel
  risultato. Se fra tre settimane le impressioni USA restano sotto le 8.000 a settimana, la prossima
  leva e' il sottotitolo (per esempio "Offline, no WiFi, CB & ham"), da decidere con Andrea.
- Mac: stesse parole di iOS in tutte e cinque le schede, per coerenza; la ricerca del Mac App Store
  e' molto piu' piccola.
