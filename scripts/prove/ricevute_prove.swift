import Foundation

final class Detti: @unchecked Sendable { var testi: [String] = [] }
var no = 0
func prova(_ ok: Bool, _ cosa: String) { print(ok ? "OK  \(cosa)" : "NO  \(cosa)"); if !ok { no += 1 } }
func nuove() -> (Ricevute, Detti) { let d = Detti(); return (Ricevute { d.testi.append($0) }, d) }
let ora = Date()

do {
    let (r, d) = nuove()
    r.risponde("A"); r.risponde("B")
    r.partito("m1", a: ["A", "B"], via: "talky1", byte: 96_000, ora: ora)
    r.arrivato("m1", a: "A", via: "talky1"); r.arrivato("m1", a: "B", via: "talky1")
    r.scade("m1", via: "talky1", ora: ora + 31)
    prova(d.testi.isEmpty, "arrivato a tutti: nessuna segnalazione")
}
do {
    let (r, d) = nuove()
    r.risponde("A"); r.risponde("B")
    r.partito("m1", a: ["A", "B"], via: "talky1", byte: 96_000, ora: ora)
    r.arrivato("m1", a: "A", via: "talky1")
    r.scade("m1", via: "talky1", ora: ora + 31); r.scade("m1", via: "talky1", ora: ora + 31)
    prova(d.testi == ["talky1 no answer"], "uno su due non risponde: una segnalazione sola")
}
do {
    let (r, d) = nuove()
    r.partito("m1", a: ["vecchio"], via: "multipeer", byte: 96_000, ora: ora)
    r.scade("m1", via: "multipeer", ora: ora + 31)
    prova(d.testi.isEmpty, "una versione vecchia non risponde: non e' un guasto")
}
do {
    let (r, d) = nuove()
    r.risponde("A")
    r.partito("m1", a: ["A"], via: "multipeer", byte: 96_000, ora: ora)
    r.scade("m1", via: "multipeer", ora: ora + 300)
    prova(d.testi.isEmpty, "Talky addormentata da iOS: la scadenza in ritardo non conta")
}
do {
    let (r, d) = nuove()
    r.risponde("A")
    r.partito("m1", a: ["A"], via: "talky1", byte: 96_000, ora: ora)
    r.perso("A"); r.perso("A"); r.scade("m1", via: "talky1", ora: ora + 31)
    prova(d.testi == ["talky1 left"], "se ne va prima di rispondere: una segnalazione sola")
}
do {
    let t = Trasmissione.nuova(nome: "Zoë | = % 📻")
    let righe = Talky1.voce(Data(count: 2 * Talky1.maxFrame + 10), t)
    prova(righe.count == 5 && Talky1.messaggio(righe[4])?.tipo == "AUDIO_END", "voce lunga: META, tre pezzi, END")
    let campi = Talky1.messaggio(righe[0])?.campi ?? [:]
    let letta = Trasmissione(campi: campi)
    prova(letta?.nomeOrigine == t.nomeOrigine && letta?.vuoleRicevuta == true && campi["stream"] == "1", "AUDIO_META andata e ritorno, anche con emoji e barre")
    prova(righe[0].allSatisfy { $0 < 128 }, "le righe sono solo ASCII, come vuole la specifica")
    let ponte = letta?.perIlPonte(arrivataDa: "x")
    prova(ponte?.vuoleRicevuta == false && ponte?.campi["ack"] == nil && ponte?.ttl == 1, "un ponte non chiede la ricevuta")
    prova(Trasmissione(campi: ["msgId": "x", "ttl": "2"])?.vuoleRicevuta == false, "una versione vecchia non la chiede")
    prova(Talky1.messaggio(Talky1.riga("AUDIO_END"))?.tipo == "AUDIO_END", "riga senza campi")
    if case .ricevuta("abc")? = IntestazioneMultipeer.spacchetta(IntestazioneMultipeer.impacchettaRicevuta(id: "abc")) {
        prova(true, "ricevuta su Multipeer") } else { prova(false, "ricevuta su Multipeer") }
    if case .trasmissione(let tm, let audio)? = IntestazioneMultipeer.spacchetta(IntestazioneMultipeer.impacchetta(t, audio: Data([1, 2, 3, 4]))) {
        prova(tm.id == t.id && tm.vuoleRicevuta && audio == Data([1, 2, 3, 4]), "voce su Multipeer") } else { prova(false, "voce su Multipeer") }
}
do {
    func f(_ v: [Float32]) -> Data { v.withUnsafeBytes { Data($0) } }
    let pcm = Talky1.pcm16(f([0, 1, -1, 2, .nan, .infinity]))
    prova([UInt8](pcm) == [0, 0, 0xFF, 0x7F, 0x01, 0x80, 0xFF, 0x7F, 0, 0, 0, 0], "voce in PCM16, valori impossibili compresi")
    let giro = Talky1.pcm16(Talky1.float32(Data([0, 0, 0xFF, 0x7F, 0x01, 0x80, 9, 0])))
    prova([UInt8](giro.prefix(6)) == [0, 0, 0xFF, 0x7F, 0x01, 0x80], "PCM16 andata e ritorno")
    prova(Talky1.float32(Data([1, 2, 3])).count == 4, "un byte spaiato non rompe niente")
    prova(Talky1.lunghezza(Data([0, 0, 1, 0])) == 256 && Talky1.lunghezza(Data([0xFF, 0xFF, 0xFF, 0xFF])) == nil && Talky1.lunghezza(Data(count: 4)) == nil, "lunghezze impossibili scartate")
    prova(Talky1.frame(Data([7])) == Data([0, 0, 0, 1, 7]), "testa del frame")
    prova(Talky1.messaggio(Data([0xFF, 0xFE, 0x00])) == nil, "la voce non si scambia per una riga")
}
do {
    let anna = NSObject(), bruno = NSObject()
    let a = ObjectIdentifier(anna), b = ObjectIdentifier(bruno)
    var t = Turno<String>()
    prova(t.prende(a, ora: ora) && !t.prende(b, ora: ora), "due insieme: si sente dal vivo solo il primo")
    t.aspetta("bruno")
    prova(t.pronte(ora: ora).isEmpty && t.aspettaQualcuno, "il secondo aspetta")
    t.parla(a, ora: ora + 1.5)
    prova(t.pronte(ora: ora + 3).isEmpty, "chi continua a parlare tiene il turno")
    t.lascia(b)
    prova(t.pronte(ora: ora + 3).isEmpty, "non lascia il turno chi non ce l'ha")
    t.lascia(a)
    prova(t.pronte(ora: ora + 3) == ["bruno"] && !t.aspettaQualcuno, "finito il primo si sente il secondo, una volta")
    _ = t.prende(a, ora: ora)
    t.aspetta("bruno")
    prova(t.pronte(ora: ora + 2) == ["bruno"], "chi sparisce senza chiudere perde il turno")
}
do {
    // Dieci secondi veri: e' l'attesa dell'altra copia, la stessa dell'app.
    let coda = DispatchQueue(label: "doppioni"), fine = DispatchSemaphore(value: 0)
    let mai = Trasmissione.nuova(nome: "Mai"), poi = Trasmissione.nuova(nome: "Poi")
    var risposte: [String] = []
    coda.sync {
        Ponte.shared.quandoArrivato(mai.id, su: coda) { risposte.append("mai") }
        Ponte.shared.quandoArrivato(poi.id, su: coda) { risposte.append("poi") }
    }
    prova(coda.sync { risposte.isEmpty }, "doppione con l'altra copia a meta': niente ricevuta subito")
    Ponte.shared.completa(poi.id)
    coda.asyncAfter(deadline: .now() + 10.5) { fine.signal() }
    fine.wait()
    prova(coda.sync { risposte } == ["poi"], "risponde solo per il messaggio arrivato intero")
}
exit(no == 0 ? 0 : 1)
