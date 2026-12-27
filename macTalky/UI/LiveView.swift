//creato da Andrea Piani - 16/10/26 - https://www.andreapiani.com - LiveView.swift
//  macTalky
//
//  Modulo Live: onde corte e CB vere dai KiwiSDR pubblici e canali POC veri
//  su Mumble, solo in ascolto. Il motore e' in Shared/RealRadio, lo stesso
//  dell'iPhone.

import SwiftUI

struct LiveView: View {
    @ObservedObject private var live = LiveRadio.shared
    @ObservedObject private var iap = IAPManager.shared
    @Binding var paywall: PaywallFocus?
    @State private var band: LiveRadio.Band = .hf
    @State private var typedFrequency = ""
    @State private var typedWrong = false
    @State private var guide: LiveRadio.Band?

    var body: some View {
        VStack(spacing: 16) {
            header
            HStack(alignment: .top, spacing: 16) {
                channelList
                    .frame(width: 300)
                VStack(spacing: 16) {
                    if band == .poc, live.isAloneInRoom, let room = live.room {
                        RoomGuide(room: room, hasWatch: false, ink: .white, accent: Talky.amber, onAccent: .black)
                    } else {
                        display
                            // Spettro, cascata e scala: frequenze basse a sinistra anche in arabo.
                            .environment(\.layoutDirection, .leftToRight)
                            .layoutPriority(1)
                    }
                    if band.isKiwi, live.hunt != nil, !live.isOutOfFreeTime { HuntCard() }
                    controls
                    if band == .poc { LiveTalkPanel() }
                    Spacer(minLength: 0)
                    if live.room == nil, live.hunt == nil { footnote }
                }
            }
        }
        .padding(24)
        .onDisappear { live.stop() }
        .sheet(item: $guide) { band in
            BandGuide(band: band, ink: .white, paper: .black, onStart: { startFromGuide(band) }, onClose: { guide = nil })
                .frame(width: 460, height: 660)
                .background(Talky.panel)
        }
        // Minuti gratis di oggi finiti: il Mac non ha video premio, solo Pro.
        .onChange(of: live.proPrompt) { _, prompt in
            guard prompt == .freeTime else { return }
            live.proPrompt = nil
            paywall = .live
        }
        .onChange(of: iap.isProUser) { _, _ in live.entitlementsChanged() }
        // La banda mostrata segue quella del ricevitore: se la CB parte da un
        // widget (talky://live/cb), la vista non deve restare sulla lista HF.
        .onAppear { if let current = live.band { band = current } }
        .onChange(of: live.band) { _, current in if let current { band = current } }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            PanelLabel(MacString.liveReceiver.text)
            Spacer()
            Button { guide = band } label: { Label(Tour.text("band_guide_open"), systemImage: "questionmark.circle") }
                .buttonStyle(ChipButtonStyle(accent: Talky.teal))
            ForEach([LiveRadio.Band.hf, .cb, .poc], id: \.self) { b in
                Button(b == .hf ? MacString.bandHF.text : b == .cb ? "CB 27 MHZ" : MacString.bandPOC.text) {
                    band = b
                    if live.isOn { live.start(b) }
                    if BandGuide.isDue(for: b) { guide = b }
                }
                .buttonStyle(ChipButtonStyle(accent: band == b ? Talky.amber : Talky.dim, filled: band == b))
            }
            Button(live.isOn ? MacString.stopCaps.text : MacString.listen.text) {
                live.isOn ? live.stop() : live.start(band)
            }
            .buttonStyle(ChipButtonStyle(accent: live.isOn ? Talky.alarm : Talky.signal, filled: true))
            .keyboardShortcut(.space, modifiers: [])
        }
    }

    /// L'ultimo tasto della guida fa quello che la guida ha appena spiegato.
    private func startFromGuide(_ chosen: LiveRadio.Band) {
        guide = nil
        switch chosen {
        case .hf: live.findVoice()
        case .cb: live.findVoice(on: .citizens)
        case .poc: if live.band != .poc { live.start(.poc) }
        }
    }

    // MARK: - Channels

    private var channelList: some View {
        ConsolePanel(padding: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if band == .cb {
                        row(title: "DX 27.555",
                            subtitle: "27.555 MHz USB · " + MacString.dxCall.text,
                            selected: live.band == .cb && live.tuning.hz == CitizensBand.dxCall) {
                            live.tuneCB(hz: CitizensBand.dxCall)
                            if live.band != .cb { live.start(.cb) }
                        }
                        ForEach(1 ... 40, id: \.self) { n in
                            row(title: "CH \(n)",
                                subtitle: "\(Tuning(hz: CitizensBand.channels[n - 1], emission: .am, bandwidth: 0).megahertzText) MHz \(CitizensBand.usualEmission(channel: n).rawValue)",
                                selected: live.band == .cb && live.cbChannel == n) {
                                live.selectCBChannel(n)
                                if live.band != .cb { live.start(.cb) }
                            }
                        }
                    } else if band == .hf {
                        ForEach(Array(live.hfChannels.enumerated()), id: \.element.id) { i, ch in
                            row(title: ch.name,
                                subtitle: "\(ch.tuning.megahertzText) MHz \(ch.tuning.emission.rawValue) · \(kindText(ch.kind))",
                                selected: live.band == .hf && live.hunt == nil && i == live.hfIndex) {
                                live.selectHF(i)
                                if live.band != .hf { live.start(.hf) }
                            }
                        }
                    } else {
                        LiveRoomsList(paywall: $paywall)
                        if live.pocChannels.isEmpty {
                            HStack(spacing: 8) {
                                if live.isScouting { ProgressView().controlSize(.small) }
                                Text(live.isScouting ? MacString.scouting.text : MacString.pressListen.text)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Talky.dim)
                            }
                            .padding(14)
                        }
                        ForEach(Array(live.pocChannels.enumerated()), id: \.element.id) { i, ch in
                            row(title: ch.server.name,
                                subtitle: [ch.server.country, MacString.peopleOnline.format(ch.users)]
                                    .filter { !$0.isEmpty }.joined(separator: " · "),
                                selected: live.band == .poc && i == live.pocIndex) {
                                live.stopScan()
                                live.selectPOC(i)
                            }
                        }
                    }
                }
                .padding(8)
            }
        }
    }

    private func row(title: String, subtitle: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                StatusLamp(color: Talky.signal, on: selected && live.state == .online)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.vfd(12, weight: .bold))
                        .foregroundStyle(selected ? Talky.amber : Talky.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(Talky.dim)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Talky.amber.opacity(0.10) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Display

    private var display: some View {
        ConsolePanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    StatusLamp(color: statusColor, on: live.isOn)
                    Text(live.isOn ? statusText : MacString.standby.text)
                        .font(.vfd(10, weight: .bold))
                        .spaziata(1.2)
                        .foregroundStyle(live.isOn ? statusColor : Talky.dim)
                        .lineLimit(1)
                    Spacer()
                    if band != .poc {
                        Text(MacString.listenOnly.text)
                            .font(.vfd(9, weight: .bold))
                            .spaziata(1.4)
                            .foregroundStyle(Talky.dim)
                    }
                }

                if band == .cb {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(cbBig)
                            .font(.vfd(48, weight: .heavy))
                            .foregroundStyle(Talky.amber)
                            .shadow(color: Talky.amberDeep.opacity(0.6), radius: 10)
                        Text(cbSmall)
                            .font(.vfd(14, weight: .bold))
                            .foregroundStyle(Talky.amber.opacity(0.8))
                        Spacer()
                        if live.squelchOn {
                            Text(live.squelchOpen ? MacString.busy.text : "SQL")
                                .font(.vfd(11, weight: .bold))
                                .foregroundStyle(live.squelchOpen ? Talky.signal : Talky.dim)
                        }
                        if let dBm = live.signalDBm, live.band == .cb {
                            Text(SignalScale.label(dBm: dBm))
                                .font(.vfd(18, weight: .bold))
                                .foregroundStyle(Talky.signal)
                        }
                    }
                    Text(cbLine)
                        .font(.vfd(11))
                        .foregroundStyle(live.squelchOpen ? Talky.signal : Talky.text)
                } else if band == .hf {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(live.tuning.megahertzText)
                            .font(.vfd(48, weight: .heavy))
                            .foregroundStyle(Talky.amber)
                            .shadow(color: Talky.amberDeep.opacity(0.6), radius: 10)
                        Text("MHz \(live.tuning.emission.rawValue)")
                            .font(.vfd(14, weight: .bold))
                            .foregroundStyle(Talky.amber.opacity(0.8))
                        Spacer()
                        if let dBm = live.signalDBm, live.band == .hf {
                            Text(SignalScale.label(dBm: dBm))
                                .font(.vfd(18, weight: .bold))
                                .foregroundStyle(Talky.signal)
                        }
                    }
                    Text(live.hfTitle + " · " + kindText(live.hfKind))
                        .font(.vfd(11))
                        .foregroundStyle(Talky.text)
                } else {
                    Text(live.channelName.isEmpty ? "- - -" : live.channelName.uppercased())
                        .font(.vfd(34, weight: .heavy))
                        .foregroundStyle(Talky.amber)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(pocLine)
                        .font(.vfd(11))
                        .foregroundStyle(live.talker != nil ? Talky.signal : Talky.text)
                }

                SegmentedMeter(level: meterLevel, segments: 24)

                if band == .poc || (band.isKiwi && !live.hasWaterfall && live.state == .online && !live.isOutOfFreeTime), live.isOn {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: live.state != .online)) { _ in
                        SoundBandsView(display: live.soundBands.display(), color: Talky.amber)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .frame(height: 230)
                }

                if band.isKiwi, live.isOn, live.hasWaterfall || live.state != .online || live.isOutOfFreeTime {
                    PanoramaView(panorama: live.panorama,
                                 tuning: live.tuning,
                                 signalDBm: live.signalDBm,
                                 words: PanoramaWords(overNoise: MacString.overNoise.text,
                                                      noiseOnly: MacString.noiseOnly.text,
                                                      waiting: live.isOutOfFreeTime ? freeTimeUp
                                                          : live.spectrumSearching ? MacString.spectrumSearching.text
                                                          : live.spectrumMissing ? MacString.spectrumMissing.text
                                                          : MacString.spectrumWaiting.text))
                        // Nella finestra piu' bassa cede altezza alla scheda della ricerca.
                        .frame(minHeight: 110, maxHeight: 230)
                        .onTapGesture { if live.isOutOfFreeTime { paywall = .live } }
                }

                HStack {
                    Text((band.isKiwi ? MacString.receiverLabel.text : MacString.serverLabel.text) + " " + (live.sourceName.isEmpty ? "--" : live.sourceName.uppercased()))
                        .font(.vfd(9, weight: .semibold))
                        .foregroundStyle(Talky.dim)
                        .lineLimit(1)
                    Spacer()
                    Text(live.sourcePlace.uppercased())
                        .font(.vfd(9, weight: .semibold))
                        .foregroundStyle(Talky.dim)
                        .lineLimit(1)
                }
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if band.isKiwi { voiceButton }
            if band == .cb { cbControls }
            mainControls
        }
        .disabled(!live.isOn)
        .opacity(live.isOn ? 1 : 0.5)
        // Strumento: tasti e frequenze da sinistra a destra anche in arabo.
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Su una riga sua: accanto agli altri tasti, nella finestra piu' stretta, non si leggeva.
    private var voiceButton: some View {
        Button { live.findVoice(on: band == .cb ? .citizens : .amateur) } label: {
            Label(Tour.text(live.hunt == .voice ? "voice_another" : "voice_someone"), systemImage: "waveform")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(ChipButtonStyle(filled: true))
        .disabled(live.hunt == .searching)
    }

    /// CB: canali o DX, modo, squelch, frequenza scritta a mano.
    private var cbControls: some View {
        HStack(spacing: 10) {
            Button(live.cbIsDX ? MacString.channelsCaps.text : "DX 27.555") { live.toggleCBSection() }
                .buttonStyle(ChipButtonStyle(accent: Talky.teal))
            Button(MacString.modeFormat.format(live.tuning.emission.rawValue)) { live.cycleCBMode() }
                .buttonStyle(ChipButtonStyle(accent: Talky.teal))
                .help(MacString.modeHelp.text)
            Button("SQL") { live.toggleSquelch() }
                .buttonStyle(ChipButtonStyle(accent: Talky.teal, filled: live.squelchOn))
                .help(MacString.squelchHelp.text)
            Spacer()
            TextField("27.555", text: $typedFrequency)
                .textFieldStyle(.roundedBorder)
                .font(.vfd(12))
                .frame(width: 90)
                .onSubmit(tuneTyped)
            Text("MHz")
                .font(.vfd(10))
                .foregroundStyle(typedWrong ? Talky.alarm : Talky.dim)
            Button(MacString.tune.text, action: tuneTyped)
                .buttonStyle(ChipButtonStyle(accent: Talky.teal))
                .disabled(typedFrequency.isEmpty)
        }
    }

    /// Accetta "27.555", "27,555" e anche "27555" (kHz).
    private func tuneTyped() {
        let text = typedFrequency.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Double(text) else {
            typedWrong = true
            return
        }
        typedWrong = !live.tuneCB(hz: Int((value < 100 ? value * 1_000_000 : value * 1000).rounded()))
    }

    private var mainControls: some View {
        HStack(spacing: 10) {
            Button { live.step(-1) } label: { Label(MacString.prev.text, systemImage: "backward.fill").labelStyle(.iconOnly) }
                .buttonStyle(ChipButtonStyle())
                .help(MacString.prev.text)
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button { live.step(1) } label: { Label(MacString.next.text, systemImage: "forward.fill").labelStyle(.iconOnly) }
                .buttonStyle(ChipButtonStyle())
                .help(MacString.next.text)
                .keyboardShortcut(.rightArrow, modifiers: [])
            if band.isKiwi {
                Button("-1 kHz") { live.nudge(kHz: -1) }
                    .buttonStyle(ChipButtonStyle(accent: Talky.teal))
                    .fixedSize()
                    .keyboardShortcut(.downArrow, modifiers: [])
                Button("+1 kHz") { live.nudge(kHz: 1) }
                    .buttonStyle(ChipButtonStyle(accent: Talky.teal))
                    .fixedSize()
                    .keyboardShortcut(.upArrow, modifiers: [])
            }
            // Lo SCAN e' solo della CB: sul POC vorrebbe dire entrare e uscire
            // da un server pubblico dopo l'altro (issue #12).
            if band == .cb {
                Button {
                    live.toggleScan()
                    if live.proPrompt != nil {
                        live.proPrompt = nil
                        paywall = .scan
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(live.isScanning ? MacString.scanOn.text : MacString.scan.text)
                        if !iap.isProUser && live.isOutOfFreeTime { ProBadge() }
                    }
                }
                .buttonStyle(ChipButtonStyle(accent: Talky.teal, filled: live.isScanning))
                    .fixedSize()
            }
            if band == .poc {
                Button(MacString.refresh.text) { live.rescanPOC() }
                    .buttonStyle(ChipButtonStyle(accent: Talky.teal))
                    .fixedSize()
                    .disabled(live.isScouting)
            }
            Spacer(minLength: 0)
            Image(systemName: "speaker.wave.2.fill")
                .foregroundStyle(Talky.dim)
            Slider(value: Binding(get: { Double(live.volume) }, set: { live.volume = Float($0) }), in: 0 ... 1)
                .frame(minWidth: 70, maxWidth: 140)
                .tint(Talky.amber)
        }
    }

    private var footnote: some View {
        Text(band == .hf ? MacString.footHF.text : band == .cb ? MacString.footCB.text : MacString.footPOC.text)
            .font(.system(size: 11))
            .foregroundStyle(Talky.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Testi

    private var meterLevel: Float {
        if live.band?.isKiwi == true, let dBm = live.signalDBm { return Float(SignalScale.fraction(dBm: dBm)) }
        return live.level
    }

    private var cbBig: String {
        live.cbChannel.map { "CH \($0)" } ?? live.tuning.megahertzText
    }

    private var cbSmall: String {
        live.cbChannel != nil ? "\(live.tuning.megahertzText) \(live.tuning.emission.rawValue)"
                              : "MHz \(live.tuning.emission.rawValue)" + (live.cbIsDX ? " · DX" : "")
    }

    private var cbLine: String {
        if live.isScanning { return live.scanHolding ? MacString.scanStoppedTX.text : MacString.scanning.text }
        if live.squelchOpen { return MacString.signalOnChannel.text }
        return live.squelchOn ? MacString.channelClear.text : MacString.squelchOff.text
    }

    private var pocLine: String {
        if let t = live.talker { return MacString.speaking.format(t.uppercased()) }
        if live.isScanning { return live.scanHolding ? MacString.scanStoppedTalk.text : MacString.scanning.text }
        if let n = live.audience { return MacString.audienceQuiet.format(n) }
        return live.sourceName.uppercased()
    }

    private var statusColor: Color {
        switch live.state {
        case .online: return Talky.signal
        case .idle, .connecting: return Talky.amber
        case .refused, .dropped: return Talky.alarm
        }
    }

    private var freeTimeUp: String { MacString.freeTimeUp.format(FreeListening.secondsPerDay / 60) }

    private var statusText: String {
        if live.isOutOfFreeTime { return freeTimeUp }
        if let left = live.freeSecondsLeft, live.state == .online {
            return MacString.liveFree.format(left / 60, left % 60)
        }
        if live.band == .poc, live.isScouting, live.pocChannels.isEmpty { return MacString.searchingChannels.text }
        if live.band == .poc, live.room == nil, live.currentPOC == nil, live.state == .idle || live.state == .connecting, !live.pocChannels.isEmpty {
            return MacString.pickServer.text
        }
        switch live.state {
        case .idle, .connecting: return MacString.connecting.text
        case .online: return MacString.live.text
        case .refused(let p), .dropped(let p):
            switch p {
            case .full: return live.band == .poc ? MacString.serverFull.text : MacString.noFreeReceiver.text
            case .refused, .needsCertificate: return MacString.accessRefused.text
            case .down: return live.band == .poc ? MacString.noLiveChannels.text : MacString.receiverListDown.text
            case .closed: return MacString.linkClosed.text
            case .timeout: return MacString.noResponse.text
            }
        }
    }

    private func kindText(_ kind: HFChannel.Kind) -> String {
        switch kind {
        case .aviation: return MacString.kindAviation.text
        case .time: return MacString.kindTime.text
        case .amateur: return MacString.kindAmateur.text
        case .citizens: return MacString.kindCitizens.text
        case .digital: return MacString.kindDigital.text
        }
    }
}
