//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - FirebaseManager.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 12/07/25.
//

import Foundation
import Combine
import FirebaseCore
import FirebaseAnalytics
import FirebaseCrashlytics
import os.log

/// Gestisce l'integrazione con Firebase Analytics e Crashlytics
class FirebaseManager: ObservableObject {
    static let shared = FirebaseManager()
    
    private let logger = Logger.shared
    
    private init() {
        logger.logInfo("FirebaseManager inizializzato")
    }
    
    // MARK: - Analytics Events
    
    /// Traccia l'avvio dell'app
    func trackAppLaunch() {
        Analytics.logEvent(AnalyticsEventAppOpen, parameters: nil)
        logger.logInfo("Analytics: App launch tracciato")
    }
    
    /// Connessione a un peer. Il nome del peer non parte: e' il nome del telefono
    /// dell'altro, quasi sempre nome e cognome di una persona che non ha accettato nulla.
    func trackDeviceConnection() {
        Analytics.logEvent("device_connection", parameters: [
            "timestamp": Date().timeIntervalSince1970
        ])
    }

    func trackDeviceDisconnection() {
        Analytics.logEvent("device_disconnection", parameters: [
            "timestamp": Date().timeIntervalSince1970
        ])
    }
    
    /// Traccia l'uso del walkie talkie
    func trackWalkieTalkieUsage(duration: TimeInterval) {
        Analytics.logEvent("walkie_talkie_usage", parameters: [
            "duration_seconds": duration,
            "timestamp": Date().timeIntervalSince1970
        ])
        logger.logInfo("Analytics: Uso walkie talkie tracciato - \(duration)s")
    }
    
    /// Traccia il cambio di frequenza
    func trackFrequencyChange(frequency: String) {
        Analytics.logEvent("frequency_change", parameters: [
            "frequency": frequency,
            "timestamp": Date().timeIntervalSince1970
        ])
        logger.logInfo("Analytics: Cambio frequenza tracciato - \(frequency)")
    }
    
    /// Traccia l'uso della modalità radio FM
    func trackRadioUsage(station: String) {
        Analytics.logEvent("radio_usage", parameters: [
            "station": station,
            "timestamp": Date().timeIntervalSince1970
        ])
        logger.logInfo("Analytics: Uso radio tracciato - \(station)")
    }
    
    /// Traccia le modifiche alle impostazioni
    func trackSettingsChange(setting: String, value: Any) {
        Analytics.logEvent("settings_change", parameters: [
            "setting_name": setting,
            "setting_value": "\(value)",
            "timestamp": Date().timeIntervalSince1970
        ])
        logger.logInfo("Analytics: Modifica impostazioni tracciata - \(setting): \(value)")
    }
    
    /// Un guasto che non ha chiuso l'app: evento per contarlo, errore non fatale per leggerlo in Crashlytics.
    /// Crashlytics raggruppa per dominio e codice, quindi il dominio e' il guasto.
    nonisolated static func record(_ fault: Fault, detail: String, code: Int) {
        os_log("%{public}@: %{public}@", type: .error, fault.rawValue, detail)
        #if !DEBUG
        Analytics.logEvent(fault.rawValue, parameters: ["detail": String(detail.prefix(100))])
        Crashlytics.crashlytics().record(error: NSError(domain: fault.rawValue, code: code,
                                                        userInfo: [NSLocalizedDescriptionKey: detail]))
        #endif
    }

    // MARK: - User Properties
    
    /// Imposta proprietà utente per Analytics
    func setUserProperty(_ value: String?, forName name: String) {
        Analytics.setUserProperty(value, forName: name)
        logger.logInfo("Analytics: Proprietà utente impostata - \(name): \(value ?? "nil")")
    }
    
    /// Imposta l'ID utente per Analytics
    func setUserId(_ userId: String?) {
        Analytics.setUserID(userId)
        logger.logInfo("Analytics: ID utente impostato - \(userId ?? "nil")")
    }
}

// MARK: - Analytics Event Names
extension FirebaseManager {
    struct AnalyticsEvents {
        static let deviceConnection = "device_connection"
        static let deviceDisconnection = "device_disconnection"
        static let walkieTalkieUsage = "walkie_talkie_usage"
        static let frequencyChange = "frequency_change"
        static let radioUsage = "radio_usage"
        static let settingsChange = "settings_change"
    }
    
    struct UserProperties {
        static let deviceType = "device_type"
        static let appVersion = "app_version"
        static let preferredLanguage = "preferred_language"
        static let hapticFeedbackEnabled = "haptic_feedback_enabled"
    }
}