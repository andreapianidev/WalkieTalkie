//creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - voce_stanze.swift
//  Due telefoni finti nella stessa stanza del server vero: uno parla e l'altro
//  sente, poi al contrario, e si scrivono. Si lancia con prova_voce_stanze.sh.

import Foundation

final class Telefono: @unchecked Sendable {
    let voce: MumbleListener
    let nome: String
    var dentro = false, puoParlare = false, altri = 0, sentiti = 0
    var letti: [String] = []

    init(_ nome: String, _ stanza: TalkyRoom) {
        self.nome = "\(nome)-\(Int.random(in: 100...999))"
        voce = MumbleListener(target: stanza.target, username: self.nome, room: stanza)
        Task { for await _ in voce.audio { sentiti += 1 } }
        Task {
            for await evento in voce.events {
                switch evento {
                case .mayTalk(let si): puoParlare = si
                case .inRoom(let si): dentro = si
                case .audience(let n): altri = n
                case .note(_, let testo): letti.append(testo)
                default: break
                }
            }
        }
    }

    func parla(_ pacchetti: Int) async {
        guard let opus = OpusEncoder(bitRate: await voce.voiceBitRate()), let turno = await voce.beginTalking() else { return }
        for i in 0..<pacchetti {
            let suono = (0..<960).map { 0.5 * sinf(2 * .pi * 440 * Float(i * 960 + $0) / 48000) }
            if let p = opus.encode(suono) { await voce.send(p, over: turno) }
            try? await Task.sleep(for: .milliseconds(20))
        }
        await voce.endTalking(over: turno)
    }
}

@main
struct Prova {
    static func aspetta(_ secondi: Double, _ fatto: () -> Bool) async -> Bool {
        let fine = Date().addingTimeInterval(secondi)
        while !fatto() {
            if Date() > fine { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    static func main() async {
        let stanza = TalkyRoom.make(), a = Telefono("ProvaA", stanza), b = Telefono("ProvaB", stanza)
        await a.voce.connect()
        let entrato = await aspetta(20) { a.dentro && a.puoParlare }
        await b.voce.connect()
        let insieme = await aspetta(20) { b.dentro && b.puoParlare && a.altri >= 1 && b.altri >= 1 }
        try? await Task.sleep(for: .seconds(1))
        await a.parla(100)
        _ = await aspetta(5) { b.sentiti >= 100 }
        await b.parla(100)
        _ = await aspetta(5) { a.sentiti >= 100 }
        let scritto = "Perché no? 3 < 5 & <b>ciao</b> 👋"
        let partito = await a.voce.write(scritto)
        let letto = await aspetta(5) { b.letti == [scritto] }
        MumbleManners.block(a.nome, on: TalkyRoom.server.id)
        _ = await a.voce.write("da un silenziato")
        let risposta = await b.voce.write("ricevuto")
        let risposto = await aspetta(5) { a.letti == ["ricevuto"] }
        try? await Task.sleep(for: .seconds(1))
        let zitto = b.letti.count == 1
        await a.voce.disconnect()
        let solo = await aspetta(5) { b.altri == 0 }
        let aNessuno = await b.voce.write("c'è qualcuno?")
        await b.voce.disconnect()
        let scrive = partito && letto && risposta && risposto
        print(scrive ? "OK  " : "NO  ", "i messaggi scritti arrivano uguali: \(b.letti) \(a.letti)")
        print(zitto ? "OK  " : "NO  ", "chi e' silenziato non si legge")
        print(solo && !aNessuno ? "OK  " : "NO  ", "da soli non si finge di aver scritto")
        print(entrato && insieme ? "OK  " : "NO  ", "tutti e due nella stanza")
        print(b.sentiti == 100 ? "OK  " : "NO  ", "da A a B: \(b.sentiti) pacchetti su 100")
        print(a.sentiti == 100 ? "OK  " : "NO  ", "da B a A: \(a.sentiti) pacchetti su 100")
        exit(scrive && zitto && solo && !aNessuno && entrato && insieme && a.sentiti == 100 && b.sentiti == 100 ? 0 : 1)
    }
}
