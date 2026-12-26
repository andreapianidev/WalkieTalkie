//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - voce_polso.swift
//  La voce dell'Apple Watch dentro una stanza del server vero: un secondo e
//  mezzo di tono fa la strada polso (16 kHz mu-law, pacchetti), iPhone
//  (RelayedMic) e Mumble, e dall'altra parte si misura che sia lo stesso tono.
//  Poi il ritorno: la voce della stanza impacchettata per il polso.
//  Si lancia con prova_voce_polso.sh.

import Foundation

final class Ascolto: @unchecked Sendable {
    let voce: MumbleListener
    var dentro = false, puoParlare = false, altri = 0
    var sentito: [Float] = []

    init(_ nome: String, _ stanza: TalkyRoom) {
        voce = MumbleListener(target: stanza.target, username: "\(nome)-\(Int.random(in: 100...999))", room: stanza)
        Task { for await pezzo in voce.audio { sentito += pezzo.samples } }
        Task {
            for await evento in voce.events {
                switch evento {
                case .mayTalk(let si): puoParlare = si
                case .inRoom(let si): dentro = si
                case .audience(let n): altri = n
                default: break
                }
            }
        }
    }
}

@main
struct Prova {
    static var falliti = 0
    static func esito(_ ok: Bool, _ testo: String) {
        print(ok ? "OK  " : "NO  ", testo)
        if !ok { falliti += 1 }
    }

    static func aspetta(_ secondi: Double, _ fatto: () -> Bool) async -> Bool {
        let fine = Date().addingTimeInterval(secondi)
        while !fatto() {
            if Date() > fine { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    /// Hz dagli attraversamenti dello zero, sulla parte centrale.
    static func tono(_ s: [Float], _ rate: Double) -> Double {
        let m = Array(s[(s.count / 4)..<(s.count * 3 / 4)])
        let passaggi = zip(m, m.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        return Double(passaggi) * rate / Double(m.count)
    }
    static func forza(_ s: [Float]) -> Float { (s.reduce(0) { $0 + $1 * $1 } / Float(max(1, s.count))).squareRoot() }

    static func main() async {
        let polso = (0..<24_000).map { 0.4 * sinf(2 * .pi * 440 * Float($0) / 16_000) }

        let giro = WristVoice.unpack(WristVoice.pack(polso))
        let errore = forza(zip(polso, giro).map { $0 - $1 }) / forza(polso)
        esito(errore < 0.03, "mu-law andata e ritorno: errore \(String(format: "%.1f", errore * 100))%")
        esito(WristPacket(WristPacket(.voice, turn: 255, voice: Data([1, 2])).data) == WristPacket(.voice, turn: 255, voice: Data([1, 2])),
              "pacchetto letto uguale a come e' scritto")
        esito(WristPacket(Data()) == nil && WristPacket(Data([99, 0])) == nil, "pacchetti rotti scartati")

        let stanza = TalkyRoom.make(), iphone = Ascolto("Polso", stanza), amico = Ascolto("Amico", stanza)
        await iphone.voce.connect()
        await amico.voce.connect()
        guard await aspetta(25, { iphone.puoParlare && amico.dentro && amico.altri >= 1 }) else {
            esito(false, "tutti e due nella stanza"); exit(1)
        }
        try? await Task.sleep(for: .seconds(1))

        // Come LiveRadio: la voce comincia ad arrivare prima che il server apra il passaggio.
        let relay = RelayedMic()
        relay.begin()
        var filler = WristFiller()
        var pezzi = stride(from: 0, to: polso.count, by: WristVoice.packetFrames).map {
            WristVoice.pack(polso[$0..<min($0 + WristVoice.packetFrames, polso.count)])
        }
        relay.feed(filler.fill(WristVoice.unpack(pezzi.removeFirst())))
        guard let turno = await iphone.voce.beginTalking() else { esito(false, "passaggio aperto"); exit(1) }
        let (coda, invio) = AsyncStream.makeStream(of: Data.self)
        let pompa = Task { for await opus in coda { await iphone.voce.send(opus, over: turno) } }
        esito(relay.open(bitRate: await iphone.voce.voiceBitRate()) { invio.yield($0) }, "codec aperto")
        for pezzo in pezzi {
            try? await Task.sleep(for: .milliseconds(120))
            relay.feed(filler.fill(WristVoice.unpack(pezzo)))
        }
        relay.close()
        invio.finish()
        await pompa.value
        await iphone.voce.endTalking(over: turno)
        _ = await aspetta(5) { amico.sentito.count >= 72_000 }

        let durata = Double(amico.sentito.count) / 48_000
        esito(abs(durata - 1.5) < 0.05, "l'amico sente \(String(format: "%.2f", durata)) s su 1.50")
        if amico.sentito.count > 1000 {
            let hz = tono(amico.sentito, 48_000)
            esito(abs(hz - 440) < 6, "il tono e' lo stesso: \(Int(hz)) Hz su 440")
            esito(forza(amico.sentito) > 0.15, "volume \(forza(amico.sentito))")
            var thinner = WristThinner()
            let ritorno = WristVoice.unpack(WristVoice.pack(thinner.thin(amico.sentito)))
            let hz16 = tono(ritorno, 16_000)
            esito(abs(hz16 - 440) < 6 && forza(ritorno) > 0.15, "verso il polso: \(Int(hz16)) Hz, \(ritorno.count) campioni a 16 kHz")
        }
        await iphone.voce.disconnect()
        await amico.voce.disconnect()
        exit(falliti == 0 ? 0 : 1)
    }
}
