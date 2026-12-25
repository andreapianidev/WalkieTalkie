//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - BridgeStage.swift
//  Talky (iOS e Mac)
//
//  Tre telefoni in fila: il primo parla, quello in mezzo passa la voce, il
//  terzo la sente anche se il primo e' troppo lontano. E' quello che fa Ponte.

import SwiftUI

struct BridgeStage: View {
    let ink: Color
    let isRunning: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Un giro: voce nella prima tratta, passaggio, seconda tratta, pausa.
    private let lap = 4.2

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !isRunning)) { timeline in
            let time = reduceMotion ? 0.62 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: lap) / lap
            // A turno parla l'uno o l'altro capo della fila.
            let backwards = !reduceMotion && !Int(timeline.date.timeIntervalSinceReferenceDate / lap).isMultiple(of: 2)
            GeometryReader { proxy in
                let size = proxy.size
                let phoneWidth = min(58, size.width * 0.17)
                let spots = [phoneWidth / 2, size.width / 2, size.width - phoneWidth / 2]
                ZStack {
                    Canvas { context, _ in
                        reach(context, size, center: spots[0], radius: size.width * 0.5 - phoneWidth * 0.2)
                        reach(context, size, center: spots[2], radius: size.width * 0.5 - phoneWidth * 0.2)
                        let first = progress(time, from: 0.05, to: 0.42), second = progress(time, from: 0.5, to: 0.87)
                        let from = backwards ? spots[2] : spots[0], to = backwards ? spots[0] : spots[2]
                        voice(context, size, from: from, to: spots[1], phoneWidth, first)
                        voice(context, size, from: spots[1], to: to, phoneWidth, second)
                    }
                    ForEach(0..<3, id: \.self) { index in
                        let place = backwards ? 2 - index : index
                        phone(phoneWidth, symbol: symbol(place), lit: isLit(place, time))
                            .position(x: spots[index], y: size.height / 2)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func progress(_ time: Double, from: Double, to: Double) -> Double? {
        (from...to).contains(time) ? (time - from) / (to - from) : nil
    }

    private func symbol(_ place: Int) -> String {
        ["mic.fill", "arrow.left.arrow.right", "speaker.wave.2.fill"][place]
    }

    private func isLit(_ place: Int, _ time: Double) -> Bool {
        switch place {
        case 0: return time < 0.42
        case 1: return time > 0.38 && time < 0.87
        default: return time > 0.8
        }
    }

    /// Fin dove arriva un telefono da solo: il terzo resta fuori.
    private func reach(_ context: GraphicsContext, _ size: CGSize, center: CGFloat, radius: CGFloat) {
        let circle = Path(ellipseIn: CGRect(x: center - radius, y: 2, width: radius * 2, height: size.height - 4))
        context.stroke(circle, with: .color(ink.opacity(0.3)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 6]))
    }

    private func voice(_ context: GraphicsContext, _ size: CGSize, from: CGFloat, to: CGFloat, _ phoneWidth: CGFloat, _ progress: Double?) {
        guard let progress else { return }
        let way: CGFloat = to > from ? 1 : -1
        let start = from + way * phoneWidth / 2, end = to - way * phoneWidth / 2
        for wave in 0..<3 {
            let t = progress * 1.3 - Double(wave) * 0.14
            guard (0...1).contains(t) else { continue }
            let x = start + (end - start) * t
            let height = size.height * (0.3 - 0.05 * Double(wave))
            var arc = Path()
            arc.move(to: CGPoint(x: x, y: size.height / 2 - height / 2))
            arc.addQuadCurve(to: CGPoint(x: x, y: size.height / 2 + height / 2),
                             control: CGPoint(x: x + way * 12, y: size.height / 2))
            context.stroke(arc, with: .color(ink.opacity(sin(t * .pi))), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    private func phone(_ width: CGFloat, symbol: String, lit: Bool) -> some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(Color.black)
            .frame(width: width, height: width * 1.9)
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(lit ? Color.yellow : Color.white.opacity(0.25), lineWidth: lit ? 2.5 : 1.5))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: width * 0.28, weight: .semibold))
                    .foregroundColor(lit ? .black : .yellow)
                    .frame(width: width * 0.7, height: width * 0.7)
                    .background(Circle().fill(lit ? Color.yellow : Color.white.opacity(0.12)))
            }
    }
}
