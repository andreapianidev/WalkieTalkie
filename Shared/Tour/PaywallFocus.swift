//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - PaywallFocus.swift
//  Talky (iOS e Mac)
//
//  Di cosa parla la pagina di Talky Pro, a seconda di dove si e' aperta. Chi ha
//  toccato lo SCAN legge dello SCAN, non "Tutto Talky senza limiti": fino alla
//  4.3 la pagina era la stessa per tutti.

import Foundation

enum PaywallFocus: String, CaseIterable, Identifiable {
    case onboarding, stations, live, scan, background, room, privateChannel, recording, sleep, equalizer, everything

    static let onboardingTrigger = "onboarding"

    var id: String { rawValue }

    /// `feature` arriva solo dall'ascolto dal vivo (LiveRadio.ProPrompt).
    init(trigger: String, feature: String? = nil) {
        switch trigger {
        case Self.onboardingTrigger: self = .onboarding
        case "radio_pro_station", "station_browser": self = .stations
        case "live_feature_attempt":
            switch feature {
            case "scan": self = .scan
            case "background": self = .background
            case "room": self = .room
            default: self = .live
            }
        case "private_channel_attempt": self = .privateChannel
        case "recording_attempt", "history_locked": self = .recording
        case "sleep_timer", "sleep_timer_locked": self = .sleep
        case "equalizer_locked": self = .equalizer
        default: self = .everything
        }
    }

    /// Titolo e sottotitolo; nil per la pagina generica, che ha quelli di sempre.
    var title: String? { self == .everything ? nil : Tour.text("paywall.focus.\(rawValue).title") }

    var subtitle: String? {
        guard self != .everything else { return nil }
        let key = "paywall.focus.\(rawValue).subtitle"
        let text = Tour.text(self == .live || self == .background ? HomeShop.shared.key(key) : key)
        // I minuti di prova stanno in un posto solo, FreeListening.
        return text.contains("%d") ? String(format: text, FreeListening.secondsPerDay / 60) : text
    }

    /// I vantaggi sopra i prezzi: prima quello che si stava cercando, e solo
    /// quelli che esistono su questa piattaforma.
    var perks: [ProPerk] { Array(wanted.filter(ProPerk.here.contains).prefix(3)) }

    private var wanted: [ProPerk] {
        switch self {
        case .onboarding: [.live, .stations, .noAds, .everyDevice]
        case .stations: [.stations, .noAds, .sleepTimer, .live, .everyDevice]
        case .live, .scan, .background, .room: [.live, .noAds, .widgets, .everyDevice]
        case .privateChannel: [.privateChannels, .recordings, .noAds, .live, .everyDevice]
        case .recording: [.recordings, .history, .noAds, .live, .stations, .everyDevice]
        case .sleep: [.sleepTimer, .stations, .noAds, .live, .everyDevice]
        case .equalizer: [.equalizer, .stations, .noAds, .live, .everyDevice]
        case .everything: [.live, .stations, .noAds, .everyDevice]
        }
    }
}
