//creato da Andrea Piani - 22/05/26 - https://www.andreapiani.com - TransmissionEntry.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 22/05/26.
//

import Foundation

/// Rappresenta una singola trasmissione audio ricevuta, persistita su disco.
struct TransmissionEntry: Codable, Identifiable {
    let id: UUID
    let peerName: String
    let timestamp: Date
    let estimatedDurationSeconds: TimeInterval

    init(id: UUID = UUID(),
         peerName: String,
         timestamp: Date = Date(),
         estimatedDurationSeconds: TimeInterval) {
        self.id = id
        self.peerName = peerName
        self.timestamp = timestamp
        self.estimatedDurationSeconds = estimatedDurationSeconds
    }

    /// Durata formattata m:ss (es. "0:08", "1:23")
    var durationFormatted: String {
        let total = max(0, Int(estimatedDurationSeconds.rounded()))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

extension Date {
    /// "adesso", "5 min fa", nella lingua dell'app.
    var ago: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        formatter.dateTimeStyle = .named
        let now = Date()
        return formatter.localizedString(for: now.timeIntervalSince(self) < 60 ? now : self, relativeTo: now)
    }
}
