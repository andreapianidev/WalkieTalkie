//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - stanza_watch.swift
//  L'amico dall'altra parte per prova_stanza_watch.sh: misura ogni passaggio
//  che arriva dal Watch e un secondo dopo risponde con tre secondi a 600 Hz.
//  Senza argomenti stampa un codice nuovo; col codice e i secondi ci resta.

import Foundation

@MainActor final class Amico {
    let voce: MumbleListener
    var dentro = false, puoParlare = false, altri = 0
    var sentito: [Float] = [], ultimo = Date(), buco = 0.0

    init(_ stanza: TalkyRoom) {
        voce = MumbleListener(target: stanza.target, username: "Amico-\(Int.random(in: 100...999))", room: stanza)
        Task { for await pezzo in voce.audio { arriva(pezzo.samples) } }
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

    func arriva(_ s: [Float]) {
        if sentito.isEmpty { dico("primo pezzo dal Watch") } else { buco = max(buco, Date().timeIntervalSince(ultimo)) }
        sentito += s
        ultimo = Date()
    }

    func dico(_ t: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
        print(f.string(from: Date()), "amico:", t); fflush(stdout)
    }

    func misura() {
        let secondi = Double(sentito.count) / 48_000
        let hz = Double(zip(sentito, sentito.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count) / secondi
        let volume = (sentito.reduce(0) { $0 + $1 * $1 } / Float(sentito.count)).squareRoot()
        dico(String(format: "dal Watch %.2f s, %.0f Hz, volume %.2f, buco massimo %.0f ms", secondi, hz, volume, buco * 1000))
        sentito = []
        buco = 0
    }

    func rispondi() async {
        guard let opus = OpusEncoder(bitRate: await voce.voiceBitRate()), let turno = await voce.beginTalking() else { return dico("NON posso parlare") }
        dico("rispondo")
        let inizio = Date()
        for i in 0..<150 {
            let suono = (0..<960).map { 0.4 * sinf(2 * .pi * 600 * Float((i * 960 + $0) % 48_000) / 48_000) }
            if let p = opus.encode(suono) { await voce.send(p, over: turno) }
            let attesa = inizio.addingTimeInterval(Double(i + 1) * 0.02).timeIntervalSinceNow
            if attesa > 0 { try? await Task.sleep(for: .seconds(attesa)) }
        }
        await voce.endTalking(over: turno)
        dico("risposta finita")
    }
}

@main
struct Prova {
    @MainActor static func main() async {
        let argomenti = CommandLine.arguments
        guard argomenti.count > 2 else { return print(TalkyRoom.make().code) }
        guard let stanza = TalkyRoom(code: argomenti[1]), let secondi = Double(argomenti[2]) else { exit(2) }
        let amico = Amico(stanza)
        await amico.voce.connect()
        let fine = Date().addingTimeInterval(secondi)
        var collegati = -1
        while Date() < fine {
            try? await Task.sleep(for: .milliseconds(100))
            if amico.altri != collegati { collegati = amico.altri; amico.dico("dentro \(amico.dentro), altri \(collegati)") }
            if !amico.sentito.isEmpty, Date().timeIntervalSince(amico.ultimo) > 1 {
                amico.misura()
                await amico.rispondi()
            }
        }
        await amico.voce.disconnect()
        exit(0)
    }
}
