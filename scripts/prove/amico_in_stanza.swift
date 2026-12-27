//creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - amico_in_stanza.swift
//  Un amico finto in una stanza vera, per provare da un telefono o un emulatore
//  la voce e la sveglia ad app chiusa. Si lancia con amico_in_stanza.sh:
//  senza argomenti crea una stanza e ne stampa il codice; col codice entra,
//  aspetta i secondi detti, scrive un messaggio, parla, resta ad ascoltare e dice
//  quanta voce ha sentito: codice, attesa, secondi di voce, secondi di ascolto.

import Foundation

final class Telefono: @unchecked Sendable {
    let voce: MumbleListener
    var dentro = false, puoParlare = false, altri = 0, sentiti = 0

    init(_ nome: String, _ stanza: TalkyRoom) {
        voce = MumbleListener(target: stanza.target, username: "\(nome)-\(Int.random(in: 100...999))", room: stanza)
        Task { for await _ in voce.audio { sentiti += 1 } }
        Task {
            for await evento in voce.events {
                switch evento {
                case .mayTalk(let si): puoParlare = si
                case .inRoom(let si): dentro = si
                case .audience(let n): altri = n
                case .note(let chi, let testo): print("messaggio di \(chi): \(testo)")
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
struct Amico {
    static func main() async {
        // Su file print scriverebbe solo alla fine: chi aspetta una riga non la vedrebbe.
        setvbuf(stdout, nil, _IOLBF, 0)
        let argomenti = CommandLine.arguments
        guard argomenti.count > 1 else { return print(TalkyRoom.make().code) }
        guard let stanza = TalkyRoom(code: argomenti[1]) else { return print("codice non valido") }
        let attesa = argomenti.count > 2 ? Double(argomenti[2]) ?? 0 : 0
        let secondi = argomenti.count > 3 ? Int(argomenti[3]) ?? 4 : 4
        let ascolto = argomenti.count > 4 ? Int(argomenti[4]) ?? 10 : 10
        let amico = Telefono("Amico", stanza)
        await amico.voce.connect()
        let limite = Date().addingTimeInterval(20)
        while !(amico.dentro && amico.puoParlare), Date() < limite { try? await Task.sleep(for: .milliseconds(100)) }
        func dico(_ cosa: String) { print(Date().formatted(date: .omitted, time: .standard), cosa, "altri: \(amico.altri), sentiti: \(amico.sentiti)") }
        dico(amico.dentro ? "dentro" : "NON dentro")
        try? await Task.sleep(for: .seconds(attesa))
        // INSIEME=1: prima di scrivere aspetta che entri qualcuno, fino a due minuti.
        if ProcessInfo.processInfo.environment["INSIEME"] != nil {
            let fine = Date().addingTimeInterval(120)
            while amico.altri == 0, Date() < fine { try? await Task.sleep(for: .milliseconds(200)) }
            try? await Task.sleep(for: .seconds(3))
        }
        // RIGHE=12: prima ne scrive altri, uno al secondo, che e' il passo ammesso dal server.
        for n in 0..<(Int(ProcessInfo.processInfo.environment["RIGHE"] ?? "") ?? 0) {
            _ = await amico.voce.write("riga \(n + 1)")
            try? await Task.sleep(for: .milliseconds(1100))
        }
        dico(await amico.voce.write("3 < 5 & ciao 👋") ? "scritto" : "NON scritto")
        dico("parlo")
        await amico.voce.keeperTalk()
        await amico.parla(secondi * 50)
        for _ in 0..<ascolto / 2 { try? await Task.sleep(for: .seconds(2)); dico("dopo") }
        await amico.voce.disconnect()
        exit(amico.dentro ? 0 : 1)
    }
}
