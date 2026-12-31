//creato da Andrea Piani - 09/11/26 - https://www.andreapiani.com - IntestazioneMultipeer.swift
//  Talky

import Foundation

/// Quello che puo' viaggiare su Multipeer con l'intestazione del ponte.
nonisolated enum MessaggioMultipeer {
    /// Una trasmissione, con la voce dopo l'intestazione.
    case trasmissione(Trasmissione, audio: Data)
    /// Il segreto della coppia, mandato una volta da chi ha accettato a mano.
    case coppia(segreto: Data)
    /// Il messaggio con questo id e' arrivato intero.
    case ricevuta(id: String)
}

/// L'intestazione del ponte su Multipeer, in testa all'audio Float32.
///
/// Le versioni vecchie suonano tutto il messaggio come campioni Float32, senza
/// guardare cosa c'e' dentro. Quindi ogni parola dell'intestazione e' un Float32
/// con i due byte alti a zero: letto come campione e' un numero subnormale sotto
/// 1e-40, cioe' silenzio, e dura un paio di millisecondi. Subito dopo viene la
/// voce, intatta e allineata, che le versioni vecchie suonano come sempre.
///
/// Parole (UInt32 little-endian, solo i 16 bit bassi usati):
///   0x4B54 0x3152 ("TK" "R1") per una trasmissione, 0x4B54 0x3150 ("TK" "P1")
///   per il segreto della coppia, 0x4B54 0x3141 ("TK" "A1") per una ricevuta; poi il numero di parole di testo, poi il testo
///   "k=v|k=v" due byte per parola. Il segreto parte solo verso chi annuncia il
///   ponte: una versione vecchia non lo riceve mai.
nonisolated enum IntestazioneMultipeer {
    private static let firma: UInt16 = 0x4B54
    private static let tipoTrasmissione: UInt16 = 0x3152
    private static let tipoCoppia: UInt16 = 0x3150
    private static let tipoRicevuta: UInt16 = 0x3141
    /// 4 KB di testo bastano e avanzano: oltre, il messaggio non e' nostro.
    private static let massimoParole = 2048
    private static let chiaveSegreto = "s"

    static func impacchetta(_ trasmissione: Trasmissione, audio: Data) -> Data {
        intestazione(tipo: tipoTrasmissione, campi: trasmissione.campi) + audio
    }

    /// Va solo a chi l'ha chiesta: una versione vecchia la prenderebbe per voce.
    static func impacchettaRicevuta(id: String) -> Data {
        intestazione(tipo: tipoRicevuta, campi: [Trasmissione.Chiave.id: id])
    }

    static func impacchettaCoppia(segreto: Data) -> Data {
        intestazione(tipo: tipoCoppia, campi: [chiaveSegreto: segreto.base64EncodedString()])
    }

    private static func intestazione(tipo: UInt16, campi: [String: String]) -> Data {
        let testo = Array(Talky1.codifica(campi).utf8.prefix(massimoParole * 2))
        var parole: [UInt16] = []
        parole.reserveCapacity(testo.count / 2 + 1)
        var i = 0
        while i < testo.count {
            let basso = UInt16(testo[i])
            let alto = i + 1 < testo.count ? UInt16(testo[i + 1]) : 0
            parole.append(basso | alto << 8)
            i += 2
        }

        var messaggio = Data()
        messaggio.reserveCapacity((3 + parole.count) * 4)
        for parola in [firma, tipo, UInt16(clamping: parole.count)] + parole {
            messaggio.append(contentsOf: [UInt8(parola & 0xFF), UInt8(parola >> 8), 0, 0])
        }
        return messaggio
    }

    /// nil se il messaggio e' Float32 nudo di una versione vecchia.
    static func spacchetta(_ messaggio: Data) -> MessaggioMultipeer? {
        let byte = [UInt8](messaggio.prefix(12))
        guard byte.count == 12 else { return nil }
        func parola(_ n: Int, da b: [UInt8]) -> UInt16? {
            let o = n * 4
            guard b[o + 2] == 0, b[o + 3] == 0 else { return nil }
            return UInt16(b[o]) | UInt16(b[o + 1]) << 8
        }
        guard parola(0, da: byte) == firma,
              let tipo = parola(1, da: byte), [tipoTrasmissione, tipoCoppia, tipoRicevuta].contains(tipo),
              let quante = parola(2, da: byte), Int(quante) <= massimoParole else { return nil }

        let fineTesto = 12 + Int(quante) * 4
        guard messaggio.count >= fineTesto else { return nil }
        let corpo = [UInt8](messaggio.subdata(in: messaggio.startIndex + 12 ..< messaggio.startIndex + fineTesto))
        var testo: [UInt8] = []
        testo.reserveCapacity(Int(quante) * 2)
        for n in 0..<Int(quante) {
            guard let p = parola(n, da: corpo) else { return nil }
            testo.append(UInt8(p & 0xFF))
            testo.append(UInt8(p >> 8))
        }
        while testo.last == 0 { testo.removeLast() }

        guard let riga = String(bytes: testo, encoding: .utf8) else { return nil }
        let campi = Talky1.decodifica(riga.split(separator: "|"))
        if tipo == tipoCoppia {
            guard let s = campi[chiaveSegreto].flatMap({ Data(base64Encoded: $0) }), s.count == 32 else { return nil }
            return .coppia(segreto: s)
        }
        if tipo == tipoRicevuta { return campi[Trasmissione.Chiave.id].map { .ricevuta(id: $0) } }
        guard let trasmissione = Trasmissione(campi: campi) else { return nil }
        let audio = messaggio.subdata(in: messaggio.startIndex + fineTesto ..< messaggio.endIndex)
        return .trasmissione(trasmissione, audio: audio)
    }
}
