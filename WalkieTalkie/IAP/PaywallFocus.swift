//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - PaywallFocus.swift
//  WalkieTalkie
//
//  Di cosa parla la pagina di Talky Pro, a seconda di dove si e' aperta. Chi ha
//  toccato lo SCAN legge dello SCAN, non "Tutto Talky senza limiti": fino alla
//  4.3 la pagina era la stessa per tutti.

import Foundation

enum PaywallFocus: String, CaseIterable {
    case onboarding, stations, live, scan, background, room, privateChannel, recording, sleep, equalizer, everything

    static let onboardingTrigger = "onboarding"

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

    /// Nome nelle chiavi `paywall.focus.<nome>.title` e `.subtitle`; nil per la
    /// pagina generica, che ha il titolo di sempre.
    var textKey: String? { self == .everything ? nil : "paywall.focus.\(rawValue)" }

    /// I tre vantaggi sopra i prezzi: prima quello che si stava cercando.
    var perks: [ProPerk] {
        switch self {
        case .onboarding: [.stations, .live, .noAds]
        case .stations: [.stations, .noAds, .sleepTimer]
        case .live, .scan, .background, .room: [.live, .noAds, .widgets]
        case .privateChannel: [.privateChannels, .recordings, .noAds]
        case .recording: [.recordings, .history, .noAds]
        case .sleep: [.sleepTimer, .stations, .noAds]
        case .equalizer: [.equalizer, .stations, .noAds]
        case .everything: [.live, .stations, .noAds]
        }
    }
}
