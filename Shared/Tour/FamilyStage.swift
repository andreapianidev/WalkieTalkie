//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - FamilyStage.swift
//  Talky (iOS e Mac)
//
//  La stanza privata di famiglia: dal Watch la voce arriva a tutti insieme,
//  poi risponde un telefono e si sente sul polso.

import SwiftUI

struct FamilyStage: View {
    let ink: Color
    let isRunning: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let turn = 2.2

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !isRunning)) { timeline in
            let time = reduceMotion ? turn / 2 : timeline.date.timeIntervalSinceReferenceDate
            let fromWatch = Int(time / turn).isMultiple(of: 2)
            let progress = time.truncatingRemainder(dividingBy: turn) / turn
            HStack(spacing: 8) {
                watch(talking: fromWatch)
                Canvas { context, size in waves(context, size, progress, rightwards: fromWatch) }
                phone(talking: !fromWatch)
                phone(talking: false)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func waves(_ context: GraphicsContext, _ size: CGSize, _ progress: Double, rightwards: Bool) {
        for wave in 0..<4 {
            let t = progress * 1.5 - Double(wave) * 0.12
            guard (0...1).contains(t) else { continue }
            let x = (rightwards ? t : 1 - t) * size.width
            let half = size.height * (0.25 + 0.12 * Double(3 - wave)) / 2
            let bulge: CGFloat = rightwards ? 10 : -10
            var arc = Path()
            arc.move(to: CGPoint(x: x - bulge / 2, y: size.height / 2 - half))
            arc.addQuadCurve(to: CGPoint(x: x - bulge / 2, y: size.height / 2 + half),
                             control: CGPoint(x: x + bulge, y: size.height / 2))
            context.stroke(arc, with: .color(ink.opacity(sin(t * .pi))), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    private func watch(talking: Bool) -> some View {
        ZStack {
            // Il cinturino, sopra e sotto la cassa.
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(ink.opacity(0.35))
                .frame(width: 40, height: 126)
            shell(talking: talking, width: 64, height: 74, corner: 20)
        }
    }

    private func phone(talking: Bool) -> some View {
        shell(talking: talking, width: 56, height: 108, corner: 13)
    }

    private func shell(talking: Bool, width: CGFloat, height: CGFloat, corner: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(Color.black)
            .frame(width: width, height: height)
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(talking ? Color.yellow : Color.white.opacity(0.25), lineWidth: talking ? 2.5 : 1.5))
            .overlay {
                Image(systemName: talking ? "mic.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(talking ? .black : .yellow)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(talking ? Color.yellow : Color.white.opacity(0.12)))
            }
    }
}
