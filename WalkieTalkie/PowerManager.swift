//creato da Andrea Piani - 15/01/25 - https://www.andreapiani.com - PowerManager.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 15/07/25.
//

import Foundation
import UIKit
import Combine

/// Gestisce l'ottimizzazione energetica dell'app
class PowerManager: ObservableObject {
    static let shared = PowerManager()
    
    private let settingsManager = SettingsManager.shared
    private var cancellables = Set<AnyCancellable>()
    
    @Published var isLowPowerModeActive = false
    @Published var batteryLevel: Float = 1.0
    @Published var batteryState: UIDevice.BatteryState = .unknown
    
    private init() {
        setupBatteryMonitoring()
        observeSettings()
        updateLowPowerMode()
    }
    
    private func setupBatteryMonitoring() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        
        // Osserva i cambiamenti della batteria
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(batteryLevelChanged),
            name: UIDevice.batteryLevelDidChangeNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(batteryStateChanged),
            name: UIDevice.batteryStateDidChangeNotification,
            object: nil
        )
        
        // Osserva il low power mode del sistema
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(systemLowPowerModeChanged),
            name: .NSProcessInfoPowerStateDidChange,
            object: nil
        )
        
        updateBatteryInfo()
    }
    
    private func observeSettings() {
        settingsManager.$isLowPowerModeEnabled
            .sink { [weak self] _ in
                self?.updateLowPowerMode()
            }
            .store(in: &cancellables)
    }
    
    @objc private func batteryLevelChanged() {
        updateBatteryInfo()
    }
    
    @objc private func batteryStateChanged() {
        updateBatteryInfo()
    }
    
    @objc private func systemLowPowerModeChanged() {
        updateLowPowerMode()
    }
    
    private func updateBatteryInfo() {
        DispatchQueue.main.async {
            self.batteryLevel = UIDevice.current.batteryLevel
            self.batteryState = UIDevice.current.batteryState
        }
    }
    
    private func updateLowPowerMode() {
        let shouldActivate = settingsManager.isLowPowerModeEnabled || 
                           ProcessInfo.processInfo.isLowPowerModeEnabled ||
                           batteryLevel < 0.2 // Attiva automaticamente sotto il 20%
        
        DispatchQueue.main.async {
            self.isLowPowerModeActive = shouldActivate
        }
    }
    
    // MARK: - Public Methods
    
    /// Ottiene l'intervallo di heartbeat ottimizzato
    func getOptimizedHeartbeatInterval() -> TimeInterval {
        return isLowPowerModeActive ? 30 : 15
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
