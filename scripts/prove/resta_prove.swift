//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - resta_prove.swift
//  Prove di quando Talky propone l'offerta a chi sta lasciando Talky Pro
//  (Shared/Tour/RestaRegole.swift), compilate insieme a quel file da
//  prova_tentativi.sh: niente StoreKit, il tempo lo decide la prova.

import Foundation

var falliti = 0
var fatti = 0

func verifica(_ condizione: Bool, _ nome: String, riga: Int = #line) {
    fatti += 1
    if condizione {
        print("ok   \(nome)")
    } else {
        falliti += 1
        print("NO   \(nome) (riga \(riga))")
    }
}

let ora = Date(timeIntervalSince1970: 1_800_000_000)
let giorno: TimeInterval = 24 * 3600
let scade = ora.addingTimeInterval(5 * giorno)
let scaduto = ora.addingTimeInterval(-40 * giorno)
let vuota = Resta.Memoria()

func proposta(_ stato: Resta.Stato, perSempre: Bool = false, primaSessione: Bool = false,
              occupato: Bool = false, memoria: Resta.Memoria = vuota, quando: Date = ora) -> Resta.Proposta? {
    Resta.proposta(stato, perSempre: perSempre, primaSessione: primaSessione, occupato: occupato,
                   memoria: memoria, ora: quando)
}

// Abbonato con il rinnovo spento: la scheda "resta" con la sua scadenza.
verifica(proposta(.inScadenza(il: scade)) == .resta(scade: scade), "rinnovo spento: si propone di restare")
verifica(proposta(.inScadenza(il: scade))?.tipo == "promo", "rinnovo spento: evento kind=promo")
verifica(proposta(.rinnova) == nil, "rinnovo acceso: niente")
verifica(proposta(.nessuno) == nil, "mai abbonato: niente")
verifica(proposta(.inScadenza(il: ora.addingTimeInterval(-1))) == nil, "scadenza gia' passata: niente promozionale")

// Chi ha il Pro per sempre non vede mai niente, in nessuno stato.
verifica(proposta(.inScadenza(il: scade), perSempre: true) == nil, "lifetime con rinnovo spento: niente")
verifica(proposta(.scaduto(il: scaduto, winBack: true), perSempre: true) == nil, "lifetime con abbonamento scaduto: niente")

// Mai al primo avvio, mai sopra un'altra scheda.
verifica(proposta(.inScadenza(il: scade), primaSessione: true) == nil, "primo avvio: niente")
verifica(proposta(.inScadenza(il: scade), occupato: true) == nil, "altra scheda aperta: niente")

// Rifiutata per quella scadenza: non torna; con una scadenza nuova si'.
do {
    var m = vuota
    m.rifiutate = [Resta.Proposta.resta(scade: scade).chiave]
    verifica(proposta(.inScadenza(il: scade), memoria: m) == nil, "gia' rifiutata per questa scadenza: niente")
    let nuova = scade.addingTimeInterval(365 * giorno)
    verifica(proposta(.inScadenza(il: nuova), memoria: m, quando: ora.addingTimeInterval(300 * giorno)) == .resta(scade: nuova),
             "scadenza nuova dopo un rinnovo: si propone di nuovo")
}

// Al massimo una volta ogni 7 giorni.
do {
    var m = vuota
    m.mostrata = ora.addingTimeInterval(-6 * giorno)
    verifica(proposta(.inScadenza(il: scade), memoria: m) == nil, "mostrata 6 giorni fa: niente")
    m.mostrata = ora.addingTimeInterval(-7 * giorno)
    verifica(proposta(.inScadenza(il: scade), memoria: m) != nil, "mostrata 7 giorni fa: di nuovo")
}

// Scaduto: solo con la win-back che Apple dichiara disponibile.
verifica(proposta(.scaduto(il: scaduto, winBack: true)) == .torna(scaduto: scaduto), "scaduto con win-back: si propone di tornare")
verifica(proposta(.scaduto(il: scaduto, winBack: true))?.tipo == "winback", "scaduto: evento kind=winback")
verifica(proposta(.scaduto(il: scaduto, winBack: false)) == nil, "scaduto senza win-back: niente")
do {
    var m = vuota
    m.rifiutate = [Resta.Proposta.torna(scaduto: scaduto).chiave]
    verifica(proposta(.scaduto(il: scaduto, winBack: true), memoria: m) == nil, "win-back rifiutata: niente")
}

// Lo stato si legge una volta al giorno.
do {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Rome")!
    var m = vuota
    verifica(Resta.daControllare(m, ora: ora, calendario: cal), "mai controllato: si controlla")
    m.controllo = ora.addingTimeInterval(-3600)
    let stessoGiorno = cal.isDate(m.controllo!, inSameDayAs: ora)
    verifica(Resta.daControllare(m, ora: ora, calendario: cal) == !stessoGiorno, "un'ora fa: solo se era ieri")
    m.controllo = ora.addingTimeInterval(-giorno)
    verifica(Resta.daControllare(m, ora: ora, calendario: cal), "ieri: si controlla")
    m.controllo = ora
    verifica(!Resta.daControllare(m, ora: ora, calendario: cal), "appena controllato: no")
}

// La memoria sopravvive al riavvio (si salva in JSON nelle impostazioni).
do {
    var m = vuota
    m.mostrata = ora
    m.rifiutate = [123]
    let dati = try! JSONEncoder().encode(m)
    verifica(try! JSONDecoder().decode(Resta.Memoria.self, from: dati) == m, "memoria salvata e riletta uguale")
}

// Il motivo: serve una scelta, e "un altro motivo" da solo non dice niente.
verifica(!Resta.inviabile(nil, testo: "ciao"), "nessuna scelta: Invia spento")
verifica(Resta.inviabile(.price, testo: ""), "scelta pronta senza testo: si invia")
verifica(!Resta.inviabile(.other, testo: "  \n "), "altro motivo vuoto: Invia spento")
verifica(Resta.inviabile(.other, testo: "troppi annunci"), "altro motivo raccontato: si invia")
verifica(Resta.ripulisci("  a\n") == "a", "testo senza spazi attorno")

print("\(fatti - falliti) su \(fatti) prove dell'offerta superate")
exit(falliti == 0 ? 0 : 1)
