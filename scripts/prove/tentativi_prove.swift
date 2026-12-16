//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - tentativi_prove.swift
//  Prove delle regole di collegamento (WalkieTalkie/Pairing/Tentativi.swift),
//  compilate insieme a quel file da prova_tentativi.sh: niente Multipeer,
//  niente simulatore, il tempo lo decide la prova.

import Foundation

var falliti = 0
var fatti = 0

func verifica(_ condizione: Bool, _ nome: String, file: String = #file, riga: Int = #line) {
    fatti += 1
    if condizione {
        print("ok   \(nome)")
    } else {
        falliti += 1
        print("NO   \(nome) (riga \(riga))")
    }
}

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func a(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// Il tocco apre il giro 1; un secondo tocco mentre aspetta non manda niente.
do {
    var t = Tentativi()
    verifica(t.invito("A", ora: t0, daUtente: true) == 1, "il tocco manda il primo invito")
    verifica(t.invito("A", ora: a(1), daUtente: true) == nil, "nessun secondo invito mentre il primo aspetta")
    verifica(t.fase("A") == .invito(numero: 1), "fase: invito 1")
}

// Nessuna risposta: giro 2 dopo 2 s, giro 3 dopo 5 s, poi ci si arrende.
do {
    var t = Tentativi()
    _ = t.invito("A", ora: t0, daUtente: true)
    verifica(t.caduto("A", motivo: .scaduto, ora: a(15)) == .riprova(numero: 2, fra: 2), "scaduto al giro 1: riprova fra 2 s")
    verifica(t.pronti(ora: a(16)).isEmpty, "il giro 2 non parte prima del tempo")
    verifica(t.pronti(ora: a(17)) == ["A"], "il giro 2 parte dopo 2 s")
    verifica(t.invito("A", ora: a(17), daUtente: false) == 2, "il giro automatico e' il 2")
    verifica(t.caduto("A", motivo: .negoziazione, ora: a(25)) == .riprova(numero: 3, fra: 5), "negoziazione caduta al giro 2: riprova fra 5 s")
    verifica(t.invito("A", ora: a(30), daUtente: false) == 3, "il giro automatico e' il 3")
    verifica(t.caduto("A", motivo: .scaduto, ora: a(45)) == .arrenditi(.scaduto), "dopo 3 giri ci si arrende")
    verifica(t.fase("A") == .fallito(.scaduto), "la riga mostra il motivo")
    verifica(t.invito("A", ora: a(50), daUtente: false) == nil, "nessun giro automatico oltre il terzo")
    verifica(t.invito("A", ora: a(60), daUtente: true) == 1, "Riprova dell'utente apre una serie nuova")
}

// Un no non si ripete da solo, il permesso negato nemmeno.
do {
    var t = Tentativi()
    _ = t.invito("A", ora: t0, daUtente: true)
    verifica(t.caduto("A", motivo: .rifiutato, ora: a(3)) == .arrenditi(.rifiutato), "rifiutato: nessun nuovo giro")
    _ = t.invito("B", ora: t0, daUtente: true)
    verifica(t.caduto("B", motivo: .permesso, ora: a(1)) == .arrenditi(.permesso), "permesso negato: nessun nuovo giro")
}

// Chi ha accettato non ripete: lo fa chi ha invitato.
do {
    var t = Tentativi()
    t.accettato("A", ora: t0)
    verifica(t.caduto("A", motivo: .negoziazione, ora: a(5)) == .arrenditi(.negoziazione), "chi accetta non richiama da solo")
}

// Niente stati appesi: invito, negoziazione e attesa hanno una scadenza.
do {
    var t = Tentativi()
    _ = t.invito("A", ora: t0, daUtente: true)
    verifica(t.scaduti(ora: a(19)).isEmpty, "invito ancora valido a 19 s")
    verifica(t.scaduti(ora: a(21)).map(\.motivo) == [.scaduto], "invito senza risposta scaduto a 21 s")

    t.inCollegamento("A", ora: a(5))
    verifica(t.fase("A") == .collegamento(numero: 1), "fase: collegamento 1")
    verifica(t.scaduti(ora: a(24)).isEmpty, "negoziazione ancora valida a 19 s")
    verifica(t.scaduti(ora: a(26)).map(\.motivo) == [.bloccato], "negoziazione ferma oltre 20 s: bloccato")

    t.accettato("B", ora: t0)
    verifica(t.scaduti(ora: a(39)).allSatisfy { $0.chiave != "B" }, "accettato ancora valido a 39 s")
    verifica(t.scaduti(ora: a(41)).contains { $0.chiave == "B" && $0.motivo == .bloccato }, "accettato fermo oltre 40 s: bloccato")

    t.collegato("A", ora: a(6))
    verifica(t.scaduti(ora: a(500)).allSatisfy { $0.chiave != "A" }, "un collegato non scade")
}

// Collegato azzera i giri: una caduta dopo apre una serie nuova.
do {
    var t = Tentativi()
    _ = t.invito("A", ora: t0, daUtente: true)
    _ = t.caduto("A", motivo: .scaduto, ora: a(15))
    _ = t.invito("A", ora: a(17), daUtente: false)
    t.collegato("A", ora: a(19))
    t.perso("A", richiamo: true, ora: a(100))
    verifica(t.fase("A") == .nuovoTentativo(numero: 1, alle: a(102)), "caduta vera: richiamo fra 2 s, serie nuova")
    verifica(t.invito("A", ora: a(102), daUtente: false) == 1, "il richiamo e' il giro 1")

    t.collegato("B", ora: t0)
    t.perso("B", richiamo: false, ora: a(10))
    verifica(t.fase("B") == nil, "chi non richiama aspetta l'invito dell'altro")
}

// Il giro pronto trova l'altro sparito: si dice, non si aspetta per sempre.
do {
    var t = Tentativi()
    _ = t.invito("A", ora: t0, daUtente: true)
    _ = t.caduto("A", motivo: .scaduto, ora: a(15))
    t.sparito("A", ora: a(17))
    verifica(t.fase("A") == .fallito(.perso), "sparito: motivo perso")
    verifica(t.fase("A")?.inCorso == false, "sparito non e' in corso")
}

// Due telefoni che si invitano nello stesso momento: decide l'uid minore, e i due lati sono d'accordo.
do {
    let a1 = "3F2A9C"
    let b1 = "9B11D0"
    verifica(Tentativi.accettoIlSuo(suo: a1, mio: b1) == true, "B accetta l'invito di A (uid minore)")
    verifica(Tentativi.accettoIlSuo(suo: b1, mio: a1) == false, "A rifiuta l'invito di B e tiene il suo")
    verifica(Tentativi.accettoIlSuo(suo: a1, mio: b1) != Tentativi.accettoIlSuo(suo: b1, mio: a1), "esattamente uno dei due accetta")
    verifica(Tentativi.accettoIlSuo(suo: nil, mio: a1) == true, "uid sconosciuto (versione vecchia): si accetta come prima")
    verifica(Tentativi.accettoIlSuo(suo: "", mio: a1) == true, "uid vuoto: si accetta")
    verifica(Tentativi.richiamoIo(suo: b1, mio: a1) == true, "dopo una caduta richiama A")
    verifica(Tentativi.richiamoIo(suo: a1, mio: b1) == false, "B aspetta")
}

// Ripartenza della ricerca quando non si trova nessuno.
do {
    verifica(!RipartenzaRicerca.tocca(inizio: t0, ultima: nil, fatte: 0, ora: a(14)), "nessuna ripartenza prima di 15 s")
    verifica(RipartenzaRicerca.tocca(inizio: t0, ultima: nil, fatte: 0, ora: a(15)), "prima ripartenza a 15 s")
    verifica(!RipartenzaRicerca.tocca(inizio: t0, ultima: a(15), fatte: 1, ora: a(40)), "la seconda non prima di 30 s dalla prima")
    verifica(RipartenzaRicerca.tocca(inizio: t0, ultima: a(15), fatte: 1, ora: a(45)), "seconda ripartenza 30 s dopo")
    verifica(!RipartenzaRicerca.tocca(inizio: t0, ultima: a(100), fatte: 4, ora: a(1000)), "al massimo 4 ripartenze per ricerca")
}

print("\n\(fatti - falliti) su \(fatti) prove passate")
exit(falliti == 0 ? 0 : 1)
