//creato da Andrea Piani - 01/08/26 - https://www.andreapiani.com - macTalkyApp.swift
//  macTalky
//
//  Walkie-talkie + radio Internet per macOS 26+. Parla con Talky iOS e
//  Talky Android sulla rete locale via protocollo TALKY1 (Bonjour + TCP).

import SwiftUI
import AppKit

/// Bootstrap di lancio: StoreKit, volume radio, permesso microfono, link di rete
/// e auto-ripresa radio. Deve girare UNA volta per esecuzione dell'app — legarlo
/// al `.task` della WindowGroup lo faceva ripartire a ogni riapertura della
/// finestra, interrompendo lo stream radio in corso.
@MainActor
final class AppBootstrap {
    static let shared = AppBootstrap()
    private var didRun = false
    /// La sessione dell'installazione: l'onboarding non era ancora stato visto
    /// quando l'app e' partita. Letto qui perche' AppBootstrap nasce al lancio.
    let primaSessione = !SettingsManager.shared.hasSeenOnboarding

    private init() {}

    func runOnce() async {
        guard !didRun else { return }
        didRun = true

        let settings = SettingsManager.shared
        let radio = RadioManager.shared
        let engine = WalkieEngine.shared

        // Ascolto dal vivo: 10 minuti gratis al giorno, SCAN compreso.
        LiveRadio.shared.proGate = { IAPManager.shared.isProUser }
        LiveRadio.shared.onSolidListen = { ReviewPrompt.shared.recordListening() }
        await IAPManager.shared.bootstrap()
        radio.setVolume(settings.radioVolume)
        engine.refreshMicPermission()
        // Al primo avvio la rete parte a onboarding finito: la richiesta di macOS
        // sulla rete locale non deve coprire la prima pagina.
        if settings.autoStartNetwork, settings.hasSeenOnboarding {
            engine.start()
        }
        // Auto-ripresa radio (impostazione utente) oppure launch argument
        // `-mac_autoplay_radio YES` (screenshot/demo).
        if settings.autoResumeRadio || UserDefaults.standard.bool(forKey: "mac_autoplay_radio") {
            radio.playStation(radio.resumeStation)
        }
        // Launch argument `-mac_window_rect "x,y,w,h"` (punti, origine
        // bottom-left): posiziona la finestra a un frame esatto per gli
        // screenshot automatizzati.
        if let rect = UserDefaults.standard.string(forKey: "mac_window_rect") {
            let p = rect.split(separator: ",").compactMap { Double($0) }
            if p.count == 4, let window = NSApp.windows.first(where: { $0.isVisible }) {
                window.setFrame(NSRect(x: p[0], y: p[1], width: p[2], height: p[3]), display: true)
            }
        }
        #if DEBUG
        if let tipo = UserDefaults.standard.string(forKey: "screenshotResta") {
            RestaOfferta.shared.mostraPerProva(tipo)
        }
        // `-mac_live cb`, con `-mac_start_section live`: la CB gia' accesa.
        if UserDefaults.standard.string(forKey: "mac_live") == "cb" {
            LiveRadio.shared.start(.cb)
        }
        #endif
    }
}

@main
struct macTalkyApp: App {
    @StateObject private var engine = WalkieEngine.shared
    @StateObject private var radio = RadioManager.shared
    @StateObject private var iap = IAPManager.shared
    @StateObject private var settings = SettingsManager.shared

    /// Stessa chiave usata da SettingsManager.showMenuBarExtra: @AppStorage è
    /// il pattern supportato per `MenuBarExtra(isInserted:)` (un binding a
    /// @StateObject qui non materializza la status item su macOS 26+).
    @AppStorage("mac_show_menubar_extra") private var menuBarInserted = true

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .environmentObject(engine)
                .environmentObject(radio)
                .environmentObject(iap)
                .environmentObject(settings)
                .frame(minWidth: 1100, minHeight: 640)
                .preferredColorScheme(.dark)
                // `.task` rigira a ogni ricostruzione della finestra: il
                // bootstrap vero è idempotente e vive in AppBootstrap, così
                // chiudere e riaprire la console non riavvia la radio né
                // ripete il bootstrap StoreKit.
                .task { await AppBootstrap.shared.runOnce() }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu(MacString.radio.text) {
                Button(radio.isPlaying ? MacString.pause.text : MacString.play.text) {
                    if radio.isPlaying {
                        radio.pauseRadio()
                    } else if radio.currentStation != nil {
                        radio.resumeRadio()
                    } else {
                        radio.playStation(radio.resumeStation)
                    }
                }
                .keyboardShortcut("p", modifiers: [.command])
                Button(MacString.nextStation.text) { radio.nextStation() }
                    .keyboardShortcut(.rightArrow, modifiers: [.command])
                Button(MacString.previousStation.text) { radio.previousStation() }
                    .keyboardShortcut(.leftArrow, modifiers: [.command])
                Divider()
                Button(MacString.stop.text) { radio.stopRadio() }
                    .keyboardShortcut(".", modifiers: [.command])
            }
        }

        Settings {
            SettingsPane()
                .environmentObject(engine)
                .environmentObject(iap)
                .environmentObject(settings)
                .environmentObject(radio)
                .preferredColorScheme(.dark)
        }

        // Mini-console nella menu bar: PTT, stato peer e controlli radio
        // sempre a portata di clic, anche a finestra chiusa.
        MenuBarExtra(isInserted: $menuBarInserted) {
            MenuBarPanel()
                .environmentObject(engine)
                .environmentObject(radio)
                .environmentObject(settings)
                .preferredColorScheme(.dark)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}
