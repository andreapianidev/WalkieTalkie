# Talky, acquisti in area euro: misura del 20/12/2026

Domanda di Andrea, 20/12/2026: «bisogna indagare su perché talky in europa zero acquisti, funziona tutto sicuri ?»

## Cosa dice App Store Connect

Prodotti, letti via API il 20/12/2026:

| Prodotto | Stato | Territori | Prezzo area euro | Prezzo USA |
|---|---|---|---|---|
| ProAnnualWT (annuale) | APPROVED | 175 su 175 | 9,99 EUR | 9,99 USD (dal 09/08/2026, prima 8,99) |
| ProWeeklyWT (settimanale) | APPROVED | 175 | 2,99 EUR (dal 09/08/2026) | 2,99 USD |
| app.immaginet.talky.pro.lifetime | APPROVED | 175 | 39,99 EUR | 34,99 USD |
| app.immaginet.talky.themes.allpack | APPROVED | 175 | | |

Nessuna offerta introduttiva su nessuno dei due abbonamenti, in nessun paese. Nessun territorio senza prezzo.

## Vendite, 30 giorni (20/11 - 19/12/2026, rapporti SALES e SUBSCRIPTION_EVENT giornalieri)

| Area | Download nuovi | Annuali nuovi | Settimanali nuovi | Per sempre |
|---|---|---|---|---|
| Area euro | 844 | 0 | 2 (DE, SI) | 2 (1 rimborsato) |
| USA | 928 | 7 | 1 | 2 |
| Resto del mondo | 3.210 | 5 (BR, CA, SE, TR, TW) | 4 | 2 (GB, HK) |

Abbonati attivi il 18/12/2026 (rapporto SUBSCRIPTION): annuali area euro 5 (FR 3, DE 2, a 9,99 EUR e uno a 19,99 EUR con prezzo conservato), USA 19, resto del mondo 10.

## Conclusione

L'annuale si compra in area euro: ci sono 5 abbonati attivi pagati in euro. Nessun prodotto manca, nessun prezzo e' fuori scala.
Lo scarto viene dagli Stati Uniti, non dall'Europa: annuale allo 0,75% dei download in USA, 0,16% nel resto del mondo.
Al tasso del resto del mondo l'area euro avrebbe fatto circa 1,3 annuali in 30 giorni: zero ha circa il 27% di probabilita', quindi rientra nel caso.

## Difetto trovato e corretto nella 4.3.1 (169)

Il paywall ricaricava i prodotti solo se lo Store non ne aveva restituito nessuno. Con una risposta parziale il piano mancante restava su "…" per tutta la sessione, e se mancava l'annuale (preselezionato) il bottone restava spento.
Lo stesso difetto e' stato trovato su OpenMaps lo stesso giorno (commit 7f1b8e44 in quel repository).
Ora iPhone, iPad e Mac richiedono i prodotti mancanti fino a tre volte, il piano acceso e' sempre uno con il prezzo, e un piano mai arrivato non si mostra. Prove: `scripts/prove/paywall_prove.swift`, eseguite da `scripts/prove/prova_tentativi.sh`.
Non e' specifico dell'Europa: non spiega da solo lo zero, toglie un modo di perdere una vendita ovunque.
