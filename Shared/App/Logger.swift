//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - Logger.swift
//  Talky (iOS e Mac)

import Foundation
import os.log

/// Sistema di logging centralizzato per l'app WalkieTalkie
class Logger {
    static let shared = Logger()
    
// Logger specifici per diverse categorie
    private let networkLogger = OSLog(subsystem: "com.andreapiani.walkietalkie", category: "Network")
    private let audioLogger = OSLog(subsystem: "com.andreapiani.walkietalkie", category: "Audio")
    private let generalLogger = OSLog(subsystem: "com.andreapiani.walkietalkie", category: "General")
    
    private init() {}
    
    // MARK: - Network Logging
    
    func logNetworkInfo(_ message: String) {
        os_log("%@", log: networkLogger, type: .info, message)
    }
    
    func logNetworkError(_ error: Error, context: String = "") {
        let errorMessage = context.isEmpty ? "\(error.localizedDescription)" : "\(context): \(error.localizedDescription)"
        os_log("%@", log: networkLogger, type: .error, errorMessage)
    }
    
    func logNetworkDebug(_ message: String) {
        os_log("%@", log: networkLogger, type: .debug, message)
    }
    
    func logNetworkWarning(_ message: String) {
        os_log("%@", log: networkLogger, type: .default, message)
    }
    
    // MARK: - Audio Logging
    
    func logAudioInfo(_ message: String) {
        os_log("%@", log: audioLogger, type: .info, message)
    }
    
    func logAudioError(_ error: Error, context: String = "") {
        let errorMessage = context.isEmpty ? "\(error.localizedDescription)" : "\(context): \(error.localizedDescription)"
        os_log("%@", log: audioLogger, type: .error, errorMessage)
    }
    
    func logAudioDebug(_ message: String) {
        os_log("%@", log: audioLogger, type: .debug, message)
    }
    
    func logAudioWarning(_ message: String) {
        os_log("%@", log: audioLogger, type: .default, message)
    }
    
    // MARK: - General Logging
    
    func logInfo(_ message: String) {
        os_log("%@", log: generalLogger, type: .info, message)
    }
    
    func logError(_ error: Error, context: String = "") {
        let errorMessage = context.isEmpty ? "\(error.localizedDescription)" : "\(context): \(error.localizedDescription)"
        os_log("%@", log: generalLogger, type: .error, errorMessage)
    }
    
    func logWarning(_ message: String) {
        os_log("%@", log: generalLogger, type: .default, "⚠️ \(message)")
    }
}
