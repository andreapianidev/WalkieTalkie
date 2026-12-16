//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - Logger.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 12/07/25.
//

import Foundation
import os.log

/// Sistema di logging centralizzato per l'app WalkieTalkie
class Logger {
    static let shared = Logger()
    
    private let subsystem = "com.andreapiani.walkietalkie"

    
    // Logger specifici per diverse categorie
    private let networkLogger = OSLog(subsystem: "com.andreapiani.walkietalkie", category: "Network")
    private let audioLogger = OSLog(subsystem: "com.andreapiani.walkietalkie", category: "Audio")
    private let uiLogger = OSLog(subsystem: "com.andreapiani.walkietalkie", category: "UI")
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
    
    // MARK: - UI Logging
    
    func logUIInfo(_ message: String) {
        os_log("%@", log: uiLogger, type: .info, message)
    }
    
    func logUIError(_ error: Error, context: String = "") {
        let errorMessage = context.isEmpty ? "\(error.localizedDescription)" : "\(context): \(error.localizedDescription)"
        os_log("%@", log: uiLogger, type: .error, errorMessage)
        

    }
    
    // MARK: - General Logging
    
    func logInfo(_ message: String) {
        os_log("%@", log: generalLogger, type: .info, message)
    }
    
    func logError(_ error: Error, context: String = "") {
        let errorMessage = context.isEmpty ? "\(error.localizedDescription)" : "\(context): \(error.localizedDescription)"
        os_log("%@", log: generalLogger, type: .error, errorMessage)
        

    }
    
    func logDebug(_ message: String) {
        os_log("%@", log: generalLogger, type: .debug, message)
    }
    
    func logWarning(_ message: String) {
        os_log("%@", log: generalLogger, type: .default, "⚠️ \(message)")
    }
}

// MARK: - Error Types

enum WalkieTalkieError: LocalizedError {
    case audioSetupFailed(underlying: Error)
    case audioTransmissionFailed(underlying: Error)
    case networkConnectionFailed(underlying: Error)
    case audioEngineNotAvailable
    case audioPermissionDenied
    case noConnectedPeers
    case invalidAudioFormat
    case invalidPeer
    
    /// Finisce negli avvisi a schermo: nella lingua di chi usa l'app. Fino
    /// alla 4.2.1 era in italiano per tutti (premere il PTT senza nessuno
    /// collegato dava "Nessun dispositivo connesso" anche in Giappone).
    var errorDescription: String? {
        switch self {
        case .audioSetupFailed, .audioEngineNotAvailable, .invalidAudioFormat:
            return "error.audio_setup".localized
        case .audioTransmissionFailed:
            return "audio_transmission_error".localized
        case .networkConnectionFailed:
            return "error.network".localized
        case .audioPermissionDenied:
            return "microphone_permission_message".localized
        case .noConnectedPeers:
            return "error.no_peers".localized
        case .invalidPeer:
            return "error.invalid_peer".localized
        }
    }
}