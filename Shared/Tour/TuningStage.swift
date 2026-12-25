//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - TuningStage.swift
//  Talky (iOS e Mac)
//
//  Le due figure animate della prima pagina dell'onboarding, dove si ascolta
//  una radio vera: le onde attorno al tasto e la scala con l'ago.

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

/// La scala di una radio: l'ago corre alla stazione e, finche' lo stream non
/// arriva, oscilla come quando si cerca il punto giusto con la manopola.
struct TuningScale: View {
    let position: CGFloat
    let settled: Bool
    @State private var needle: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Canvas { context, size in
                    for tick in 0...40 {
                        let x = 1 + CGFloat(tick) / 40 * (size.width - 2)
                        let height = size.height * (tick % 5 == 0 ? 0.6 : 0.32)
                        context.fill(Path(CGRect(x: x - 0.5, y: size.height - height, width: 1, height: height)),
                                     with: .color(.white.opacity(tick % 5 == 0 ? 0.6 : 0.3)))
                    }
                }
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(settled ? Color.yellow : Color.orange)
                    .frame(width: 3)
                    .offset(x: needle * (proxy.size.width - 3))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
        .task(id: "\(position) \(settled)") { move() }
    }

    /// Dove si ferma l'ago: la frequenza FM della stazione, o un punto fisso
    /// ricavato dal numero per quelle che esistono solo in rete.
    static func position(frequency: String, id: Int) -> CGFloat {
        if let mhz = Double(frequency), (87.5...108).contains(mhz) {
            return CGFloat((mhz - 87.5) / 20.5)
        }
        return 0.1 + CGFloat(id * 37 % 80) / 100
    }

    private func move() {
        if reduceMotion {
            needle = position
        } else if settled {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.55)) { needle = position }
        } else {
            needle = max(0, position - 0.07)
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                needle = min(1, position + 0.07)
            }
        }
    }
}
