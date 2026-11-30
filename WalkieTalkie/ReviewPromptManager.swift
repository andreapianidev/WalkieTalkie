//creato da Andrea Piani - 05/08/26 - https://www.andreapiani.com - ReviewPromptManager.swift
//  WalkieTalkie
//

import Foundation
import StoreKit
import UIKit
import FirebaseAnalytics

/// Decide QUANDO chiedere la recensione, e soprattutto quando non chiederla.
///
/// Perché esiste: al 5 agosto 2026 Talky aveva 18 recensioni totali e 2,11 di
/// media, con 9 recensioni da una stella. Un campione così piccolo è dominato da
/// chi si è arrabbiato, perché chi è contento non recensisce mai spontaneamente.
/// Non c'era alcun punto nell'app in cui la recensione venisse chiesta: l'unica
/// voce che arrivava allo Store era quella di chi aveva un problema.
///
/// Il criterio è uno solo: **chiedere solo dopo che l'app ha dimostrato di
/// funzionare**. Non al lancio, non a tempo, non dopo N aperture — dopo una
/// conversazione vera, cioè almeno `minimumSuccessfulTransmissions` trasmissioni
/// completate mentre almeno un peer era connesso. Se il walkie non ha mai
/// funzionato per quell'utente, il prompt non parte: sarebbe un invito a
/// lasciare la stella che già ci manca.
///
/// Apple limita comunque il prompt a 3 volte per 365 giorni e può ignorarlo
/// del tutto; questo manager aggiunge i propri limiti sopra, non sotto.
/// Nessun `ObservableObject`: non c'è UI che lo osservi, e la conformance sotto
/// `@MainActor` richiederebbe un `objectWillChange` nonisolated per niente.
@MainActor
final class ReviewPromptManager {

    static let shared = ReviewPromptManager()

    // MARK: - Soglie

    /// Trasmissioni riuscite (con almeno un peer connesso) prima di poter chiedere.
    /// Tre e non una: la prima può essere fortunata, tre significano che la
    /// coppia di device si è trovata e ha retto.
    private let minimumSuccessfulTransmissions = 3

    /// Distanza minima fra due richieste, anche fra versioni diverse. Apple ne
    /// concede 3 all'anno: chiederle tutte a distanza di giorni le sprecherebbe.
    private let minimumIntervalBetweenPrompts: TimeInterval = 120 * 24 * 60 * 60

    // MARK: - Storage

    private enum Keys {
        static let successfulTransmissions = "review_successful_transmissions"
        static let lastPromptDate = "review_last_prompt_date"
        static let lastPromptVersion = "review_last_prompt_version"
        static let radioListens = "review_radio_listens"
        static let radioListenDays = "review_radio_listen_days"
        static let paywallClosedAt = "review_paywall_closed_at"
    }

    /// Dopo un paywall chiuso si aspetta: chi ha appena detto no a un acquisto
    /// e' il momento peggiore per chiedere un voto.
    private let quietAfterPaywall: TimeInterval = 10 * 60

    /// La radio la usa la maggior parte di chi installa, e il walkie solo chi
    /// ha un secondo Talky vicino: contando solo le trasmissioni la richiesta
    /// non arrivava quasi a nessuno. Anche qui solo dopo che ha funzionato:
    /// tre ascolti veri (`radioListenSeconds` di fila) in almeno due giorni.
    /// Contano insieme la radio via internet e CB, HF e POC dal vivo: dalla 4.0
    /// il dal vivo e' l'uso principale, e fino alla 4.2 non contava.
    private let minimumRadioListens = 3
    private let minimumRadioDays = 2
    static let radioListenSeconds: TimeInterval = 90

    private let defaults = UserDefaults.standard

    private var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    private init() {}

    // MARK: - Eventi

    /// Da chiamare quando una trasmissione si chiude AVENDO avuto almeno un peer
    /// connesso. `connectedPeerCount` a zero significa che l'utente ha premuto PTT
    /// nel vuoto: non è un successo e non deve contare.
    func recordTransmission(connectedPeerCount: Int) {
        guard connectedPeerCount > 0 else { return }
        let count = defaults.integer(forKey: Keys.successfulTransmissions) + 1
        defaults.set(count, forKey: Keys.successfulTransmissions)
        Logger.shared.logInfo("Trasmissioni riuscite con almeno un peer: \(count)")
        requestReviewIfAppropriate()
    }

    /// Da chiamare quando una stazione ha suonato `radioListenSeconds` di fila,
    /// o quando il ricevitore dal vivo e' rimasto in linea per
    /// `LiveRadio.solidListenSeconds`.
    func recordListening() {
        let count = defaults.integer(forKey: Keys.radioListens) + 1
        defaults.set(count, forKey: Keys.radioListens)
        var days = Set(defaults.stringArray(forKey: Keys.radioListenDays) ?? [])
        days.insert(Self.dayStamp.string(from: Date()))
        defaults.set(Array(days), forKey: Keys.radioListenDays)
        requestReviewIfAppropriate()
    }

    private static let dayStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var walkieWorked: Bool {
        defaults.integer(forKey: Keys.successfulTransmissions) >= minimumSuccessfulTransmissions
    }

    private var radioWorked: Bool {
        defaults.integer(forKey: Keys.radioListens) >= minimumRadioListens
            && (defaults.stringArray(forKey: Keys.radioListenDays)?.count ?? 0) >= minimumRadioDays
    }

    // MARK: - Decisione

    /// Da chiamare quando il paywall si chiude, con o senza acquisto.
    func paywallClosed() {
        defaults.set(Date(), forKey: Keys.paywallClosedAt)
    }

    /// Niente richiesta sopra un paywall o un annuncio a tutto schermo, ne'
    /// nei minuti dopo un paywall chiuso. Non segna niente: l'ascolto o la
    /// trasmissione successiva riprova.
    private var screenIsQuiet: Bool {
        let ads = AdManager.shared
        guard !ads.isPaywallVisible, !ads.appOpen.isPresenting else { return false }
        if let closed = defaults.object(forKey: Keys.paywallClosedAt) as? Date,
           Date().timeIntervalSince(closed) < quietAfterPaywall {
            return false
        }
        if #available(iOS 16.0, *) {
            let live = LiveRadio.shared
            guard !live.isOutOfFreeTime, live.proPrompt == nil else { return false }
        }
        return true
    }

    private var isAppropriate: Bool {
        guard walkieWorked || radioWorked else { return false }
        guard screenIsQuiet else { return false }
        // Mai due volte sulla stessa versione: se l'utente ha già visto il
        // prompt e non ha recensito, riproporglielo sulla stessa build è solo
        // fastidio.
        if defaults.string(forKey: Keys.lastPromptVersion) == currentVersion { return false }
        if let last = defaults.object(forKey: Keys.lastPromptDate) as? Date,
           Date().timeIntervalSince(last) < minimumIntervalBetweenPrompts {
            return false
        }
        return true
    }

    private func requestReviewIfAppropriate() {
        guard isAppropriate else { return }
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else { return }

        // Segna PRIMA di chiedere: se il sistema decide di non mostrare nulla
        // (quota Apple esaurita) non dobbiamo riprovare al PTT successivo.
        defaults.set(Date(), forKey: Keys.lastPromptDate)
        defaults.set(currentVersion, forKey: Keys.lastPromptVersion)

        // Mezzo secondo di ritardo: il prompt arriva a PTT rilasciato, non
        // sopra il gesto dell'utente.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if #available(iOS 16.0, *) {
                AppStore.requestReview(in: scene)
            } else {
                SKStoreReviewController.requestReview(in: scene)
            }
            Analytics.logEvent("review_prompt_shown", parameters: [
                "successful_transmissions": self.defaults.integer(forKey: Keys.successfulTransmissions),
                "radio_listens": self.defaults.integer(forKey: Keys.radioListens)
            ])
        }
    }

    // MARK: - Reset

    /// Azzera il conteggio delle trasmissioni, chiamato da "Ripristina impostazioni".
    ///
    /// Volutamente NON tocca `lastPromptDate` / `lastPromptVersion`: se l'utente
    /// ha già visto il prompt, resettare le preferenze non deve diventare il modo
    /// per farglielo rivedere. Il ripristino riporta indietro le sue impostazioni,
    /// non la nostra quota di richieste.
    func resetTransmissionCount() {
        defaults.removeObject(forKey: Keys.successfulTransmissions)
    }
}
