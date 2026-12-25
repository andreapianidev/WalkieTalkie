//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - RadioChecks.swift
//  WalkieTalkie

import AVFoundation
import Combine
import CoreBluetooth
import Foundation

/// Wi-Fi, Bluetooth e volume del telefono, riletti ogni secondo mentre la guida
/// al collegamento e' aperta: chi accende il Wi-Fi vede sparire l'avviso da solo.
final class RadioChecks: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published private(set) var wifiOn = true
    /// Nil finche' non si sa: serve il permesso Bluetooth, che si chiede solo
    /// se l'utente tocca "Controlla il Bluetooth".
    @Published private(set) var bluetoothOn: Bool?
    @Published private(set) var volume: Float = 1

    private var central: CBCentralManager?
    private var timer: Timer?

    var canAskBluetooth: Bool { central == nil && CBManager.authorization == .notDetermined }

    func start() {
        guard timer == nil else { return }
        if CBManager.authorization == .allowedAlways { checkBluetooth() }
        read()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.read() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        central = nil
    }

    func checkBluetooth() {
        guard central == nil else { return }
        // Senza l'avviso di sistema: la guida dice gia' cosa fare.
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: bluetoothOn = true
        case .poweredOff: bluetoothOn = false
        default: bluetoothOn = nil
        }
    }

    private func read() {
        let wifi = Self.isWiFiOn()
        if wifi != wifiOn { wifiOn = wifi }
        let level = AVAudioSession.sharedInstance().outputVolume
        if level != volume { volume = level }
    }

    /// iOS non dice se il Wi-Fi e' acceso, solo se si e' collegati a una rete,
    /// che al walkie non serve. `awdl0`, l'interfaccia con cui i telefoni Apple
    /// si parlano direttamente, e' attiva solo a Wi-Fi acceso.
    static func isWiFiOn() -> Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return true }
        defer { freeifaddrs(list) }
        var next = list
        var hasAWDL = false
        while let entry = next?.pointee {
            next = entry.ifa_next
            guard String(cString: entry.ifa_name) == "awdl0" else { continue }
            hasAWDL = true
            if entry.ifa_flags & UInt32(IFF_UP) != 0 { return true }
        }
        // Nessuna `awdl0` da leggere: meglio tacere che accusare il Wi-Fi.
        return !hasAWDL
    }
}
