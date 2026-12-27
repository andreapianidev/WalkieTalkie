//creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - BandGuide.swift
//  Talky (iOS e Mac)
//
//  Cosa sono HF, CB e POC, spiegato con le scene di BandStage. Si apre da sola
//  la prima volta che si sceglie una banda, poi dal tasto "Come funziona".

import SwiftUI

@available(iOS 16.0, macOS 13.0, *)
struct BandGuidePage: Identifiable {
    let scene: BandScene
    let id: String
    /// Le voci da spiegare una per una: segno disegnato nella scena, testo.
    var legend: [(sign: String, key: String)] = []
    /// Le cose che chi apre la banda per la prima volta si chiede: simbolo, testo.
    var facts: [(symbol: String, key: String)] = []

    static let screenLegend = [("1", "band_screen_1"), ("2", "band_screen_2"), ("3", "band_screen_3")]

    static func all(for band: LiveRadio.Band) -> [BandGuidePage] {
        switch band {
        case .hf: [BandGuidePage(scene: .skip, id: "band_hf_what",
                                 facts: [("clock", "band_hf_fact_hours"), ("waveform", "band_hf_fact_hiss"), ("list.bullet", "band_hf_fact_list")]),
                   BandGuidePage(scene: .hunt, id: "band_hf_hunt",
                                 facts: [("timer", "band_hf_fact_wait"), ("forward.fill", "band_fact_another"), ("airplane", "band_hf_fact_none")]),
                   BandGuidePage(scene: .screen, id: "band_screen", legend: screenLegend)]
        case .cb: [BandGuidePage(scene: .truck, id: "band_cb_what",
                                 facts: [("sun.max.fill", "band_cb_fact_day"), ("truck.box.fill", "band_cb_fact_19"), ("waveform", "band_cb_fact_quiet")]),
                   BandGuidePage(scene: .channels, id: "band_cb_hunt",
                                 facts: [("timer", "band_cb_fact_wait"), ("forward.fill", "band_fact_another"), ("antenna.radiowaves.left.and.right", "band_cb_fact_none")]),
                   BandGuidePage(scene: .screen, id: "band_screen", legend: screenLegend),
                   BandGuidePage(scene: .keys, id: "band_cb_keys",
                                 legend: [("SQL", "band_key_sql"), ("AM", "band_key_mode"), ("DX", "band_key_dx"), ("SCAN", "band_key_scan")])]
        case .poc: [BandGuidePage(scene: .server, id: "band_poc_what",
                                  facts: [("person.fill", "band_poc_fact_name"), ("lock.fill", "band_poc_fact_rooms")]),
                    BandGuidePage(scene: .crowd, id: "band_poc_choose",
                                  facts: [("speaker.wave.1.fill", "band_poc_fact_quiet"), ("arrow.clockwise", "band_poc_fact_refresh")]),
                    BandGuidePage(scene: .talk, id: "band_poc_talk",
                                  facts: [("hand.raised.fill", "band_poc_fact_private"), ("mic.fill", "band_poc_fact_mic"), ("ear", "band_poc_fact_listen")])]
        }
    }
}

@available(iOS 16.0, macOS 13.0, *)
struct BandGuide: View {
    let band: LiveRadio.Band
    let ink: Color
    let paper: Color
    /// L'ultimo tasto: cerca una voce, o sul POC apre l'elenco dei canali.
    let onStart: () -> Void
    let onClose: () -> Void

    #if DEBUG
    @State private var index = max(0, UserDefaults.standard.integer(forKey: "provaPagina") - 1)
    #else
    @State private var index = 0
    #endif

    private var pages: [BandGuidePage] { BandGuidePage.all(for: band) }
    private var isLast: Bool { index == pages.count - 1 }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(verbatim: band.rawValue.uppercased())
                    .font(.system(size: 15, weight: .heavy, design: .monospaced))
                    .foregroundColor(.yellow)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black))
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                Spacer()
                Button(Tour.text(isLast ? "chat_close" : "resta.why.skip"), action: onClose)
                    .buttonStyle(.plain)
                    .font(.body.weight(.semibold))
                    .foregroundColor(ink.opacity(0.7))
                    .frame(minHeight: 44)
            }
            ScrollView(showsIndicators: false) { content(pages[index]) }
                .id(index)
                .transition(.opacity)
            HStack(spacing: 7) {
                ForEach(pages.indices, id: \.self) { i in
                    Capsule().fill(ink.opacity(i == index ? 1 : 0.25)).frame(width: i == index ? 22 : 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 12) {
                if index > 0 {
                    Button { turn(-1) } label: {
                        Image(systemName: "chevron.backward")
                            .font(.body.weight(.bold))
                            .foregroundColor(ink)
                            .frame(width: 52, height: 52)
                            .background(Circle().stroke(ink.opacity(0.4), lineWidth: 1.5))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Tour.text("band_back"))
                }
                Button { isLast ? onStart() : turn(1) } label: {
                    Text(Tour.text(!isLast ? "band_next" : band == .poc ? "band_poc_open" : "voice_someone"))
                        .font(.body.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundColor(paper)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Capsule().fill(ink))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private func turn(_ step: Int) {
        withAnimation(.easeInOut(duration: 0.25)) { index = min(pages.count - 1, max(0, index + step)) }
    }

    private func content(_ page: BandGuidePage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            BandStage(scene: page.scene)
            Text(Tour.text(page.id + "_title"))
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(Tour.text(page.id + "_body"))
                .font(.body)
                .opacity(0.85)
            ForEach(page.legend, id: \.key) { sign, key in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: sign)
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .foregroundColor(.yellow)
                        .padding(.horizontal, 8)
                        .frame(minWidth: page.legend.count > 3 ? 54 : 28, minHeight: 26)
                        .background(Capsule().fill(Color.black))
                    Text(Tour.text(key)).font(.callout)
                }
            }
            ForEach(page.facts, id: \.key) { symbol, key in
                HStack(spacing: 14) {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.yellow)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.black))
                        .accessibilityHidden(true)
                    Text(Tour.text(key)).font(.callout)
                }
            }
        }
        .foregroundColor(ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func seenKey(_ band: LiveRadio.Band) -> String { "talky_band_guide_\(band.rawValue)" }

    /// Vero una volta sola per banda. Nelle schermate per lo Store mai.
    static func isDue(for band: LiveRadio.Band) -> Bool {
        let saved = UserDefaults.standard
        guard !saved.bool(forKey: "screenshotMode"), !saved.bool(forKey: seenKey(band)) else { return false }
        saved.set(true, forKey: seenKey(band))
        return true
    }
}

/// A che punto e' la ricerca di una voce, in parole: dove si cerca, chi si e'
/// trovato, cosa fare quando non parla nessuno.
@available(iOS 16.0, macOS 13.0, *)
struct HuntCard: View {
    @ObservedObject private var live = LiveRadio.shared

    private var isCB: Bool { live.huntGround == .citizens }
    private var noAnswer: Bool {
        if case .refused = live.state { return true }
        return live.hunt == .nothing && !isCB
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            sign.frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.footnote).foregroundColor(.white.opacity(0.8))
                if noAnswer || live.hunt == .nothing || live.hunt == .weather {
                    HStack(spacing: 8) {
                        chip("voice_retry") { live.findVoice(on: live.huntGround) }
                        if isCB, !noAnswer { chip("hunt_try_hf") { live.findVoice() } }
                    }
                    .padding(.top, 6)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundColor(.white)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(live.hunt == .voice ? Color.green.opacity(0.7) : .white.opacity(0.12), lineWidth: 1))
        // Lo strumento attorno e' sempre da sinistra a destra, il testo no.
        .environment(\.layoutDirection, Bundle.main.preferredLocalizations.first == "ar" ? .rightToLeft : .leftToRight)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var sign: some View {
        if live.hunt == .searching, !noAnswer {
            ProgressView().tint(.yellow)
        } else {
            Image(systemName: noAnswer ? "wifi.exclamationmark" : live.hunt == .voice ? "person.wave.2.fill"
                : live.hunt == .weather ? "airplane" : "moon.zzz.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(live.hunt == .voice ? .green : .yellow)
        }
    }

    private var title: String {
        if noAnswer { return Tour.text("voice_failed_title") }
        switch live.hunt {
        case .voice: return Tour.text("voice_live_title")
        case .weather: return Tour.text("voice_weather_title")
        case .nothing: return Tour.text("hunt_cb_none_title")
        case .searching, nil: return Tour.text("voice_searching_title")
        }
    }

    private var detail: String {
        if noAnswer { return Tour.text("voice_failed_body") }
        switch live.hunt {
        case .voice where isCB:
            let place = live.cbChannel.map { "CH \($0)" } ?? "\(live.tuning.megahertzText) MHz"
            return String(format: Tour.text("hunt_cb_live"), place, live.receiverKm ?? 0)
        case .voice: return String(format: Tour.text("voice_live_body"), live.receiverKm ?? 0)
        case .weather: return Tour.text("voice_weather_body")
        case .nothing: return Tour.text("hunt_cb_none_body")
        case .searching, nil: return Tour.text(isCB ? "hunt_cb_searching" : "voice_searching_body")
        }
    }

    private func chip(_ key: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(Tour.text(key))
                .font(.footnote.weight(.bold))
                .foregroundColor(.black)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Capsule().fill(Color.yellow))
        }
        .buttonStyle(.plain)
    }
}
