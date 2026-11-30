//creato da Andrea Piani - 30/11/26 - https://www.andreapiani.com - ReviewPrompt.swift
//  macTalky
//
//  La richiesta di recensione sul Mac, con le regole di ReviewPromptManager
//  dell'iPhone: si chiede solo dopo che Talky ha funzionato. Fino alla 4.1.2
//  il Mac non chiedeva mai il voto. Niente Firebase qui, come nel resto di
//  macTalky.

import AppKit
import StoreKit

@MainActor
final class ReviewPrompt {
    static let shared = ReviewPrompt()

    /// Trasmissioni arrivate ad almeno un Talky collegato.
    private let minimumTransmissions = 3
    /// Ascolti riusciti (radio o dal vivo) in giorni diversi.
    private let minimumListens = 3
    private let minimumListenDays = 2
    /// Apple concede 3 richieste all'anno: distanziate, non bruciate in pochi giorni.
    private let minimumInterval: TimeInterval = 120 * 24 * 60 * 60
    /// Chi ha appena chiuso un paywall ha detto no a un acquisto: non e' il
    /// momento di chiedergli un voto.
    private let quietAfterPaywall: TimeInterval = 10 * 60
    static let radioListenSeconds: TimeInterval = 90

    private enum Keys {
        static let transmissions = "review_successful_transmissions"
        static let listens = "review_radio_listens"
        static let listenDays = "review_radio_listen_days"
        static let lastDate = "review_last_prompt_date"
        static let lastVersion = "review_last_prompt_version"
        static let paywallClosedAt = "review_paywall_closed_at"
    }

    private let defaults = UserDefaults.standard
    /// Il paywall e' a schermo adesso.
    var paywallOnScreen = false

    private init() {}

    func recordTransmission() {
        defaults.set(defaults.integer(forKey: Keys.transmissions) + 1, forKey: Keys.transmissions)
        askIfAppropriate()
    }

    func recordListening() {
        defaults.set(defaults.integer(forKey: Keys.listens) + 1, forKey: Keys.listens)
        var days = Set(defaults.stringArray(forKey: Keys.listenDays) ?? [])
        days.insert(Self.dayStamp.string(from: Date()))
        defaults.set(Array(days), forKey: Keys.listenDays)
        askIfAppropriate()
    }

    func paywallClosed() {
        paywallOnScreen = false
        defaults.set(Date(), forKey: Keys.paywallClosedAt)
    }

    private static let dayStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    private var talkyWorked: Bool {
        if defaults.integer(forKey: Keys.transmissions) >= minimumTransmissions { return true }
        return defaults.integer(forKey: Keys.listens) >= minimumListens
            && (defaults.stringArray(forKey: Keys.listenDays)?.count ?? 0) >= minimumListenDays
    }

    private var screenIsQuiet: Bool {
        guard !paywallOnScreen else { return false }
        if let closed = defaults.object(forKey: Keys.paywallClosedAt) as? Date,
           Date().timeIntervalSince(closed) < quietAfterPaywall {
            return false
        }
        let live = LiveRadio.shared
        return !live.isOutOfFreeTime && live.proPrompt == nil
    }

    private func askIfAppropriate() {
        guard talkyWorked, screenIsQuiet else { return }
        if defaults.string(forKey: Keys.lastVersion) == currentVersion { return }
        if let last = defaults.object(forKey: Keys.lastDate) as? Date,
           Date().timeIntervalSince(last) < minimumInterval {
            return
        }
        // Serve una finestra di Talky davanti: dal solo menu nella barra non
        // si chiede niente, la richiesta ricomparira' al prossimo ascolto.
        guard NSApp.isActive,
              let controller = NSApp.keyWindow?.contentViewController
        else { return }

        // Segnato prima: se Apple decide di non mostrare nulla non si riprova
        // a ogni ascolto.
        defaults.set(Date(), forKey: Keys.lastDate)
        defaults.set(currentVersion, forKey: Keys.lastVersion)
        AppStore.requestReview(in: controller)
    }
}
