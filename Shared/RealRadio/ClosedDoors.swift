//creato da Andrea Piani - 01/01/27 - https://www.andreapiani.com - ClosedDoors.swift
//  Talky
//
//  I server pubblici che fanno entrare solo chi presenta un certificato.
//  Talky entra senza, quindi rispondono no a ogni tentativo, e il ping
//  dell'elenco non lo dice: lo si scopre una volta sola e per `keptDays`
//  giorni non si propongono piu'. Poi si riprova, le regole di un server
//  cambiano. Gemello di ClosedDoors.kt. Ogni voce e' "host:porta" e il giorno.

import Foundation

nonisolated enum ClosedDoors {
    static let keptDays = 30

    static func today(_ now: Date = Date()) -> Int { Int(now.timeIntervalSince1970 / 86_400) }

    static func closed(_ saved: [String: Int], today: Int) -> Set<String> {
        Set(saved.filter { fresh($0.value, today) }.keys)
    }

    static func adding(_ server: String, to saved: [String: Int], today: Int) -> [String: Int] {
        var kept = saved.filter { fresh($0.value, today) }
        kept[server] = today
        return kept
    }

    private static func fresh(_ day: Int, _ today: Int) -> Bool { (0 ..< keptDays).contains(today - day) }
}
