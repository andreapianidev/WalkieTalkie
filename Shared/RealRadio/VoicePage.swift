//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - VoicePage.swift
//  Talky (iOS e Mac)
//
//  La prima pagina dell'onboarding: un tasto solo, e si sente una persona che
//  sta parlando in quel momento. L'audio non parte mai da solo.

import SwiftUI

@available(iOS 16.0, macOS 13.0, *)
struct VoicePage: View {
    let ink: Color
    let paper: Color
    let words: PanoramaWords
    let titleFont: Font
    let bodyFont: Font
    var scopeHeight: CGFloat = 170
    /// Il primo tocco, e i secondi passati prima di sentire qualcuno.
    var onTap: () -> Void = {}
    var onHeard: (_ seconds: Int, _ kind: String) -> Void = { _, _ in }

    @ObservedObject private var live = LiveRadio.shared
    @State private var tappedAt: Date?

    private var failed: Bool {
        guard live.hunt != nil else { return false }
        if case .refused = live.state { return true }
        return live.hunt == .nothing
    }

    var body: some View {
        VStack(spacing: 22) {
            if live.hunt == nil {
                listenButton
                    .transition(.scale(scale: 1.1).combined(with: .opacity))
            } else {
                receiver
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
            VStack(spacing: 10) {
                Text(title).font(titleFont)
                Text(detail).font(bodyFont).opacity(0.8)
            }
            .foregroundColor(ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.vertical)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: live.hunt)
        .onChange(of: live.state) { state in
            guard state == .online, let tappedAt, live.hunt == .voice || live.hunt == .weather else { return }
            onHeard(Int(Date().timeIntervalSince(tappedAt).rounded()), live.hunt == .voice ? "voice" : "weather")
            self.tappedAt = nil
        }
    }

    private var title: String {
        if failed { return Tour.text("voice_failed_title") }
        switch live.hunt {
        case nil, .nothing: return Tour.text("voice_title")
        case .searching: return Tour.text("voice_searching_title")
        case .voice: return Tour.text("voice_live_title")
        case .weather: return Tour.text("voice_weather_title")
        }
    }

    private var detail: String {
        if failed { return Tour.text("voice_failed_body") }
        switch live.hunt {
        case nil, .nothing: return Tour.text("voice_body")
        case .searching: return Tour.text("voice_searching_body")
        case .voice: return String(format: Tour.text("voice_live_body"), live.receiverKm ?? 0)
        case .weather: return Tour.text("voice_weather_body")
        }
    }

    private var listenButton: some View {
        Button(action: listen) {
            ZStack {
                BroadcastRings(color: ink)
                    .frame(width: 260, height: 260)
                Circle()
                    .fill(ink)
                    .frame(width: 148, height: 148)
                VStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: 40, weight: .semibold))
                    Text(Tour.text("voice_button"))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                }
                .foregroundColor(paper)
                .frame(width: 124)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Tour.text("voice_button"))
    }

    private var receiver: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: "\(live.tuning.megahertzText) MHz")
                        .font(.system(size: 26, weight: .heavy, design: .monospaced))
                        .foregroundColor(.yellow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 8)
                    if live.hunt == .searching { ProgressView().tint(.yellow) }
                }
                Text(live.sourcePlace.isEmpty ? " " : live.sourcePlace)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1)
                PanoramaView(panorama: live.panorama, tuning: live.tuning, signalDBm: live.signalDBm, words: words)
                    .frame(height: scopeHeight)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))

            Button(action: listen) {
                Label(Tour.text(failed || live.hunt == .weather ? "voice_retry" : "voice_another"), systemImage: "forward.fill")
                    .font(.body.weight(.semibold))
                    .foregroundColor(ink)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().stroke(ink.opacity(0.5), lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .disabled(live.hunt == .searching && !failed)
            .opacity(live.hunt == .searching && !failed ? 0.35 : 1)
        }
    }

    private func listen() {
        if live.hunt == nil { onTap() }
        tappedAt = Date()
        live.findVoice()
    }
}
