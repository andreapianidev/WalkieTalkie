//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - PairingSteps.swift
//  WalkieTalkie

import Foundation

/// I passi della guida al primo collegamento e la regola che li fa avanzare.
/// Tipo puro: si prova sul Mac con `scripts/prove/prova_guida.sh`.
enum PairingStep: Int, CaseIterable {
    /// Talky anche sull'altro telefono.
    case install
    /// I due telefoni si cercano.
    case search
    /// Invito partito o accettato, si aspetta la risposta.
    case join
    /// Collegati: ognuno dei due fa sentire la sua voce.
    case voice

    /// Il passo segue quello che succede davvero, anche se l'altro telefono e'
    /// arrivato prima: un invito ricevuto al primo passo porta avanti da solo,
    /// un collegamento caduto riporta alla ricerca.
    static func current(otherIsReady: Bool, connected: Bool, joining: Bool, seesSomeone: Bool) -> PairingStep {
        if connected { return .voice }
        if joining { return .join }
        return otherIsReady || seesSomeone ? .search : .install
    }
}

/// Cosa impedisce ai due telefoni di trovarsi, dalla causa che blocca tutto a
/// quella piu' improbabile. Se ne mostra una alla volta, con la sua soluzione.
enum PairingObstacle: String, Equatable {
    case localNetwork, wifiOff, bluetoothOff, otherPhone

    /// Quanto si cerca prima di dare la colpa all'altro telefono: due Talky
    /// vicine si trovano in 2-6 secondi.
    static let patience: TimeInterval = 12

    static func first(networkDenied: Bool, wifiOn: Bool, bluetoothOn: Bool?, searching: TimeInterval) -> PairingObstacle? {
        if networkDenied { return .localNetwork }
        if !wifiOn { return .wifiOff }
        if bluetoothOn == false { return .bluetoothOff }
        return searching >= patience ? .otherPhone : nil
    }
}
