//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - TuningStage.swift
//  Talky (iOS e Mac)
//
//  Le onde attorno al tasto: la prima pagina dell'onboarding e la guida al
//  collegamento mentre cerca l'altro telefono.

import SwiftUI

/// Le onde che partono dal tasto finche' non lo si tocca.
struct BroadcastRings: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let phase = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate / 3.2
                let inner = 74.0, outer = Double(min(size.width, size.height)) / 2 - 2
                for ring in 0..<3 {
                    let t = (phase + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                    let radius = inner + (outer - inner) * t
                    let circle = Path(ellipseIn: CGRect(x: size.width / 2 - radius, y: size.height / 2 - radius,
                                                        width: radius * 2, height: radius * 2))
                    context.stroke(circle, with: .color(color.opacity(0.55 * (1 - t))), lineWidth: 2.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
