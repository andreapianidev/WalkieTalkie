//
//  OnboardingStrings.swift
//  WalkieTalkie
//
//  Created by Assistant on 12/07/25.
//

import Foundation

struct OnboardingStrings {
    // MARK: - Page 1: real listening
    static let listenTitle = NSLocalizedString("onboarding_listen_title", tableName: "Tour", comment: "Page 1 title, before anything plays")
    static let listenBody = NSLocalizedString("onboarding_listen_body", tableName: "Tour", comment: "Page 1 body, before anything plays")
    static let listenButton = NSLocalizedString("onboarding_listen_button", tableName: "Tour", comment: "Big round button that starts a radio station")
    static let listenLiveTitle = NSLocalizedString("onboarding_listen_live_title", tableName: "Tour", comment: "Page 1 title while a station plays")
    static let listenLiveBody = NSLocalizedString("onboarding_listen_live_body", tableName: "Tour", comment: "Page 1 body while a station plays")
    static let listenAnother = NSLocalizedString("onboarding_listen_another", tableName: "Tour", comment: "Button: play another station")
    static let listenFailedTitle = NSLocalizedString("onboarding_listen_failed_title", tableName: "Tour", comment: "The station did not start")
    static let listenFailedBody = NSLocalizedString("onboarding_listen_failed_body", tableName: "Tour", comment: "The station did not start: what to do")

    // MARK: - Page 3: two Talky (the walkie needs Talky on the other phone too)
    static let twoTalkyTitle = NSLocalizedString("onboarding_two_talky_title", comment: "Page 2 title: the walkie needs two Talky")
    static let twoTalkyBody = NSLocalizedString("onboarding_two_talky_body", comment: "Page 2 body: install Talky on the other phone too")
    static let twoTalkyRange = NSLocalizedString("onboarding_two_talky_range", comment: "Page 2: range 10-30 m, Wi-Fi and Bluetooth on")
    static let p2SameWiFi = NSLocalizedString("onboarding_p2_same_wifi", comment: "Page 2: Mac/Android need the same Wi-Fi network")

    // MARK: - Page 3: push to talk
    static let p3Body = NSLocalizedString("onboarding_p3_ptt_body", comment: "Page 3 body")

    // MARK: - Page 2: live bands
    static let liveTitle = NSLocalizedString("onboarding.live.title", comment: "Live radio page title")
    static let liveSubtitle = NSLocalizedString("onboarding.live.subtitle", comment: "Live radio page subtitle")
    static let liveHF = NSLocalizedString("onboarding.live.hf", comment: "What HF offers")
    static let liveCB = NSLocalizedString("onboarding.live.cb", comment: "What CB offers")
    static let livePOC = NSLocalizedString("onboarding.live.poc", comment: "What POC offers")
    static let liveNote = NSLocalizedString("onboarding.live.note", comment: "Listen only, free minutes per day (%d)")

    // MARK: - Permissions sheet
    static let micTitle = NSLocalizedString("onboarding_mic_title", comment: "Permissions sheet title, microphone only")
    static let permissionsDescription = NSLocalizedString("onboarding_mic_description", comment: "Why the microphone: the walkie; live CB and radio work without it")
    static let microphonePermission = NSLocalizedString("onboarding_microphone_permission", comment: "Microphone permission label")
    static let microphonePermissionWhy = NSLocalizedString("onboarding_permission_mic_why", comment: "Why microphone is needed")

    // MARK: - Page 4: where to start (before any permission)
    static let startTitle = NSLocalizedString("onboarding_start_title", comment: "Where do you start?")
    static let startFriend = NSLocalizedString("onboarding_start_friend", comment: "I have a friend nearby")
    static let startFriendDetail = NSLocalizedString("onboarding_start_friend_detail", comment: "Goes to the walkie")
    static let startSolo = NSLocalizedString("onboarding_start_solo", comment: "I'm on my own")
    static let startSoloDetail = NSLocalizedString("onboarding_start_solo_detail", comment: "Keeps the radio playing")

    // MARK: - Actions
    static let continueButton = NSLocalizedString("onboarding_continue", comment: "Continue button")
    // `allowPermissionsButton` e' stato eliminato di proposito: era l'etichetta
    // direttiva ("Consenti") davanti al prompt microfono che ha fatto rifiutare
    // la 2.44 per 5.1.1(iv). Il foglio permessi usa `continueButton`. Non
    // reintrodurre una stringa direttiva qui.
    static let skipButton = NSLocalizedString("onboarding_skip", comment: "Skip button (onboarding pages only, never on the permissions sheet)")
    static let backButton = NSLocalizedString("onboarding_back", comment: "Back button")

    // MARK: - First Run Coach (post-onboarding)
    static let coachNoPeersTitle = NSLocalizedString("coach_no_peers_title", comment: "Coach: no peers title")
    static let coachNoPeersBody = NSLocalizedString("coach_no_peers_body", comment: "Coach: no peers body")
    static let coachPressPTTTitle = NSLocalizedString("coach_press_ptt_title", comment: "Coach: press PTT title")
    static let coachPressPTTBody = NSLocalizedString("coach_press_ptt_body", comment: "Coach: press PTT body")
    static let coachDismiss = NSLocalizedString("coach_dismiss", comment: "Coach dismiss button")
}
