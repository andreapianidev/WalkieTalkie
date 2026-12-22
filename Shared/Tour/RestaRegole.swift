//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - RestaRegole.swift
//  Talky (iOS e Mac)
//
//  Quando proporre l'offerta a chi sta lasciando Talky Pro (RestaOfferta in
//  Resta.swift). Solo Foundation, cosi' scripts/prove/prova_tentativi.sh lo
//  compila e lo prova sul Mac senza StoreKit.

import Foundation

nonisolated struct Resta {
    enum Stato: Equatable {
        case nessuno
        case rinnova
        /// Abbonato (anche in tolleranza o in riprova di pagamento) con il
        /// rinnovo spento: Pro fino a quella data.
        case inScadenza(il: Date)
        case scaduto(il: Date, winBack: Bool)
    }

    enum Proposta: Equatable {
        case resta(scade: Date)
        case torna(scaduto: Date)

        var tipo: String {
            switch self {
            case .resta: "promo"
            case .torna: "winback"
            }
        }

        /// Il rifiuto vale per quella scadenza: se l'utente si riabbona e
        /// poi spegne di nuovo il rinnovo, la scadenza e' un'altra.
        var chiave: Double {
            switch self {
            case .resta(let data), .torna(let data): data.timeIntervalSince1970.rounded()
            }
        }
    }

    /// Perche' se ne va, chiesto dopo il "No, grazie". Il nome finisce in fondo
    /// alla mail e negli eventi: non dipende dalla lingua.
    enum Motivo: String, CaseIterable, Identifiable {
        case price, rarely, nobody, broken, once, other

        var id: String { rawValue }
        var chiave: String { "resta.why.\(rawValue)" }
    }

    static func ripulisci(_ testo: String) -> String {
        testo.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Basta una scelta; con "un altro motivo" ci vuole anche due parole.
    static func inviabile(_ motivo: Motivo?, testo: String) -> Bool {
        guard let motivo else { return false }
        return motivo != .other || ripulisci(testo).count >= 3
    }

    struct Memoria: Codable, Equatable {
        var controllo: Date?
        var mostrata: Date?
        var rifiutate: [Double] = []
    }

    static let pausa: TimeInterval = 7 * 24 * 3600

    /// Lo stato dell'abbonamento si legge al massimo una volta al giorno.
    static func daControllare(_ memoria: Memoria, ora: Date, calendario: Calendar = .current) -> Bool {
        guard let ultimo = memoria.controllo else { return true }
        return !calendario.isDate(ultimo, inSameDayAs: ora)
    }

    static func proposta(_ stato: Stato, perSempre: Bool, primaSessione: Bool, occupato: Bool,
                         memoria: Memoria, ora: Date) -> Proposta? {
        // Chi ha comprato Talky Pro per sempre non ha niente da rinnovare.
        if perSempre || primaSessione || occupato { return nil }
        if let mostrata = memoria.mostrata, ora.timeIntervalSince(mostrata) < pausa { return nil }
        let proposta: Proposta
        switch stato {
        case .nessuno, .rinnova:
            return nil
        case .inScadenza(let il):
            guard il > ora else { return nil }
            proposta = .resta(scade: il)
        case .scaduto(let il, let winBack):
            guard winBack else { return nil }
            proposta = .torna(scaduto: il)
        }
        return memoria.rifiutate.contains(proposta.chiave) ? nil : proposta
    }
}
