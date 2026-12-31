//creato da Andrea Piani - 31/12/26 - https://www.andreapiani.com - Turno.swift
//  Talky (iOS e Mac)
//
//  Android manda la voce a pezzi mentre parla: con due che parlano insieme i
//  pezzi si alternavano nella stessa coda e non si capiva nessuno dei due. Si
//  sente dal vivo il primo, l'altro si suona intero appena il primo ha finito.

import Foundation

nonisolated struct Turno<Voce> {
    /// Chi tace da tanto senza aver chiuso il messaggio lascia il turno.
    static var pazienza: TimeInterval { 2 }

    private var inOnda: (chi: ObjectIdentifier, visto: Date)?
    private var inAttesa: [Voce] = []

    var aspettaQualcuno: Bool { !inAttesa.isEmpty }

    private func libero(_ ora: Date) -> Bool {
        inOnda.map { ora.timeIntervalSince($0.visto) >= Self.pazienza } ?? true
    }

    /// Al primo pezzo di un messaggio: vero se si puo' sentire dal vivo.
    mutating func prende(_ chi: ObjectIdentifier, ora: Date = Date()) -> Bool {
        guard inOnda?.chi == chi || libero(ora) else { return false }
        inOnda = (chi, ora)
        return true
    }

    mutating func parla(_ chi: ObjectIdentifier, ora: Date = Date()) {
        if inOnda?.chi == chi { inOnda?.visto = ora }
    }

    mutating func lascia(_ chi: ObjectIdentifier) {
        if inOnda?.chi == chi { inOnda = nil }
    }

    mutating func aspetta(_ voce: Voce) { inAttesa.append(voce) }

    /// Le voci intere che adesso si possono suonare, nell'ordine in cui sono finite.
    mutating func pronte(ora: Date = Date()) -> [Voce] {
        guard libero(ora) else { return [] }
        defer { inAttesa = [] }
        return inAttesa
    }
}
