//
//  OnboardingStrings.swift
//  WalkieTalkie
//
//  Created by Assistant on 12/07/25.
//

import Foundation

struct OnboardingStrings {
    // MARK: - Page 3: two Talky (the walkie needs Talky on the other phone too)
    static let twoTalkyTitle = NSLocalizedString("onboarding_two_talky_title", comment: "Page 2 title: the walkie needs two Talky")
    static let twoTalkyBody = NSLocalizedString("onboarding_two_talky_body", comment: "Page 2 body: install Talky on the other phone too")
    static let twoTalkyRange = NSLocalizedString("onboarding_two_talky_range", comment: "Page 2: range 10-30 m, Wi-Fi and Bluetooth on")
    static let p2SameWiFi = NSLocalizedString("onboarding_p2_same_wifi", comment: "Page 2: Mac/Android need the same Wi-Fi network")

    // MARK: - Page 3: push to talk
    static let p3Body = NSLocalizedString("onboarding_p3_ptt_body", comment: "Page 3 body")

    // MARK: - Permissions sheet
    static let micTitle = NSLocalizedString("onboarding_mic_title", comment: "Permissions sheet title, microphone only")
    static let permissionsDescription = NSLocalizedString("onboarding_mic_description", comment: "Why the microphone: the walkie; live CB and radio work without it")
    static let microphonePermission = NSLocalizedString("onboarding_microphone_permission", comment: "Microphone permission label")
    static let microphonePermissionWhy = NSLocalizedString("onboarding_permission_mic_why", comment: "Why microphone is needed")

    // MARK: - Page 4: where to start (before any permission)
    static let startTitle = NSLocalizedString("onboarding_start_title", comment: "Where do you start?")
    static let startFriend = NSLocalizedString("start_pair", tableName: "Tour", comment: "I have a friend nearby")
    static let startFriendDetail = NSLocalizedString("start_pair_detail", tableName: "Tour", comment: "Opens the pairing guide")
    static let startSolo = NSLocalizedString("onboarding_start_solo", comment: "I'm on my own")
    static let startSoloDetail = NSLocalizedString("start_solo_detail", tableName: "Tour", comment: "Keeps the live voice playing")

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
