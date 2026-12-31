//creato da Andrea Piani - 31/12/26 - https://www.andreapiani.com - Talky1.swift
//  Talky (iOS e Mac)
//
//  La parte del protocollo TALKY1 uguale su iPhone e Mac: le righe di controllo,
//  i frame, la voce in PCM16, la connessione. Specifica in docs/TALKY1.md,
//  gemella di Android in protocol/TalkyProtocol.kt.

import Foundation
import Network

nonisolated enum Talky1 {
    static let versione = "TALKY1"
    /// Oltre, nessuno legge: tutti scartano i frame sopra 1 MB.
    static let maxFrame = 1024 * 1024

    /// TCP da solo non si accorge di chi esce dal Wi-Fi senza salutare: dopo 90 s di silenzio la connessione cade.
    static var connessione: NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 30
        tcp.keepaliveInterval = 10
        tcp.keepaliveCount = 6
        // Con della voce ancora senza risposta il keepalive non parte: vale questo.
        tcp.connectionDropTime = 90
        return NWParameters(tls: nil, tcp: tcp)
    }

    // MARK: righe

    static func riga(_ tipo: String, _ campi: [String: String] = [:]) -> Data {
        Data("\(versione)|\(tipo)|\(codifica(campi))\n".utf8)
    }

    static func messaggio(_ frame: Data) -> (tipo: String, campi: [String: String])? {
        guard frame.starts(with: Data("\(versione)|".utf8)), let testo = String(data: frame, encoding: .utf8) else { return nil }
        let parti = testo.trimmingCharacters(in: .newlines).split(separator: "|", omittingEmptySubsequences: false)
        guard parti.count >= 2 else { return nil }
        return (String(parti[1]), decodifica(parti.dropFirst(2)))
    }

    static func codifica(_ campi: [String: String]) -> String {
        campi.map { "\(protetto($0.key))=\(protetto($0.value))" }.joined(separator: "|")
    }

    static func decodifica(_ parti: some Sequence<Substring>) -> [String: String] {
        var campi: [String: String] = [:]
        for parte in parti {
            guard let uguale = parte.firstIndex(of: "=") else { continue }
            let chiave = String(parte[..<uguale]), valore = String(parte[parte.index(after: uguale)...])
            campi[chiave.removingPercentEncoding ?? chiave] = valore.removingPercentEncoding ?? valore
        }
        return campi
    }

    /// Solo ASCII: `alphanumerics` comprende anche le lettere accentate, che la specifica vuole codificate.
    private static let liberi = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    private static func protetto(_ testo: String) -> String {
        testo.addingPercentEncoding(withAllowedCharacters: liberi) ?? testo
    }

    // MARK: frame

    static func frame(_ contenuto: Data) -> Data {
        withUnsafeBytes(of: UInt32(contenuto.count).bigEndian) { Data($0) } + contenuto
    }

    /// Quanto e' lungo il frame annunciato dai quattro byte di testa; nil se nessuno puo' averlo mandato davvero.
    static func lunghezza(_ testa: Data) -> Int? {
        guard testa.count == 4 else { return nil }
        let byte = testa.reduce(0) { $0 << 8 | Int($1) }
        return (1 ... maxFrame).contains(byte) ? byte : nil
    }

    /// AUDIO_META, la voce e, se non sta in un frame, AUDIO_END: da spedire di seguito.
    static func voce(_ pcm16: Data, _ trasmissione: Trasmissione) -> [Data] {
        let pezzi = VoiceMessage.frames(pcm16, size: maxFrame)
        var campi = trasmissione.campi
        campi["byteCount"] = "\(pcm16.count)"
        campi["sampleRate"] = "48000"
        campi["channels"] = "1"
        campi["encoding"] = "pcm_s16le"
        if pezzi.count > 1 { campi[Trasmissione.Chiave.flusso] = "1" }
        return [riga("AUDIO_META", campi)] + pezzi + (pezzi.count > 1 ? [riga("AUDIO_END")] : [])
    }

    // MARK: voce

    static func pcm16(_ floatPCM: Data) -> Data {
        floatPCM.withUnsafeBytes { campioni in
            var uscita = Data(capacity: campioni.count / 2)
            for i in stride(from: 0, to: campioni.count - 3, by: 4) {
                let campione = campioni.loadUnaligned(fromByteOffset: i, as: Float32.self)
                // Un NaN, da un microfono o dalla rete, in Int16 chiude l'app.
                let valore = campione.isFinite ? Int16(max(-1, min(1, campione)) * Float32(Int16.max)) : 0
                Swift.withUnsafeBytes(of: valore.littleEndian) { uscita.append(contentsOf: $0) }
            }
            return uscita
        }
    }

    static func float32(_ pcm16: Data) -> Data {
        pcm16.withUnsafeBytes { campioni in
            var uscita = Data(capacity: campioni.count * 2)
            for i in stride(from: 0, to: campioni.count - 1, by: 2) {
                let intero = Int16(littleEndian: campioni.loadUnaligned(fromByteOffset: i, as: Int16.self))
                Swift.withUnsafeBytes(of: max(-1, Float32(intero) / Float32(Int16.max))) { uscita.append(contentsOf: $0) }
            }
            return uscita
        }
    }
}
