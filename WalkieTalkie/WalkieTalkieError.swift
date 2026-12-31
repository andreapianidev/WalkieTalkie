//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - WalkieTalkieError.swift
//  WalkieTalkie

import Foundation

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
