//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - AudioManager.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 12/07/25.
//

import Foundation
import AVFoundation
import Combine
import os.log

/// Gestisce la sessione audio, i permessi e la riproduzione della voce ricevuta.
/// Niente audio finto: quello che si sente arriva da un telefono vicino, da un
/// ricevitore HF o da un canale POC veri.
class AudioManager: ObservableObject {
    static let shared = AudioManager()
    
    // Riproduzione della voce ricevuta, tutta sul main. Un engine e un player
    // che restano vivi e una coda di buffer, come sul Mac: prima ogni messaggio
    // fermava quello in corso, e la completion del vecchio buffer (che scatta
    // anche su stop) spegneva subito anche il nuovo. Con il ponte i messaggi
    // ritrasmessi arrivano in ritardo e si sovrappongono spesso alla risposta.
    private var playbackAudioEngine: AVAudioEngine?
    private var playbackPlayerNode: AVAudioPlayerNode?
    private var playbackSampleRate: Double = 0
    private var framesInCoda = 0 {
        didSet { if isSounding != (framesInCoda > 0) { isSounding = framesInCoda > 0 } }
    }
    /// Chi parla in ogni buffer in coda, il primo e' quello che suona.
    private var vociInCoda: [String?] = []
    /// Sul main, quando comincia a sentirsi la voce di un altro.
    var onTalker: ((String) -> Void)?
    private var avvioRitardato: DispatchWorkItem?
    private var spegnimento: DispatchWorkItem?

    private enum Coda {
        /// Audio in attesa oltre il quale quello nuovo si scarta: meglio perdere
        /// un messaggio che sentire la conversazione troppo in ritardo. Ce ne stanno due dei piu' lunghi.
        static let massimoInAttesa = VoiceMessage.longest * 2
        /// Pochi frame da Android vanno in underrun se partono subito.
        static let preroll: Double = 0.15
        static let attesaPreroll: Double = 0.12
        /// Senza niente in coda per questo tempo l'engine si spegne.
        static let spegniDopo: Double = 3
    }
    private let logger = Logger.shared
    
    @Published var hasAudioPermission = false
    /// Una voce ricevuta sta ancora suonando: dura piu' dell'indicatore di ricezione.
    @Published private(set) var isSounding = false
    
    private init() {
        checkAudioPermission()
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            let motore = note.object as AnyObject
            MainActor.assumeIsolated { self?.uscitaCambiata(motore) }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.chiudiSeFerma() }
        }
    }

    /// Cuffie collegate o staccate a meta' messaggio: iOS ferma il motore, il resto si sente dall'uscita nuova.
    private func uscitaCambiata(_ motore: AnyObject) {
        guard let engine = playbackAudioEngine, engine === motore else { return }
        do {
            try engine.start()
            if isSounding { playbackPlayerNode?.playIfRunning() }
        } catch {
            Faults.shared.report(.voiceNotPlayed, "walkie device changed", error)
        }
        chiudiSeFerma()
    }
    
    // MARK: - Audio Session Setup
    
    /// Al primo telefono collegato, non all'avvio: aprire Talky fermava la musica di altre app. E non al
    /// messaggio, che partirebbe in ritardo.
    func prendiSessione() {
        guard RadioManager.shared.currentStation == nil else { return }
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, 
                                       mode: .default, 
                                       options: [.defaultToSpeaker, .allowBluetoothHFP])
            try audioSession.setActive(true)
            logger.logAudioInfo("Audio session configurata correttamente")
        } catch {
            logger.logAudioError(error, context: "Configurazione audio session")
        }
    }
    
    // MARK: - Permissions
    
    func requestAudioPermission() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                self?.hasAudioPermission = granted
                self?.logger.logAudioInfo("Permesso microfono: \(granted ? "concesso" : "negato")")
            }
        }
    }
    
    private func checkAudioPermission() {
        let status = AVAudioSession.sharedInstance().recordPermission
        hasAudioPermission = status == .granted
    }
    
    /// Quanto dura un messaggio: Float32 mono a 48 kHz, come viaggia fra i telefoni.
    static func seconds(ofPCM bytes: Int) -> TimeInterval {
        Double(bytes) / (4 * VoiceResampler.rate)
    }

    func playReceivedAudio(_ data: Data, talker: String? = nil) {
        // Il chiamante (MultipeerManager) invoca questo metodo da una coda globale
        // di background. Le mutazioni dei player (playbackAudioEngine,
        // playbackPlayerNode) devono avvenire sullo stesso thread: si serializza
        // sul main, la copia del breve buffer PCM PTT costa poco.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.logger.logAudioDebug("Riproduzione audio ricevuto: \(data.count) bytes")

            // Usa AVAudioEngine per riprodurre i dati PCM raw
            self.playPCMAudio(data, talker: talker)
        }
    }
    
    private func playPCMAudio(_ data: Data, talker: String?) {
        // La frequenza del messaggio, non quella delle cuffie: a quella ci pensa il mixer.
        let sampleRate = VoiceResampler.rate
        guard let player = preparaRiproduzione(sampleRate: sampleRate),
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                         channels: 1, interleaved: false) else {
            logger.logAudioError(NSError(domain: "AudioManager", code: -1, userInfo: [NSLocalizedDescriptionKey: "Riproduzione non disponibile"]), context: "Configurazione riproduzione")
            return
        }

        let spazio = Int(sampleRate * Coda.massimoInAttesa) - framesInCoda
        let frameCount = min(data.count / MemoryLayout<Float32>.size, Int(sampleRate * VoiceMessage.longest), spazio)
        guard frameCount > 0 else {
            logger.logAudioWarning("Coda di riproduzione piena: messaggio da \(data.count) bytes scartato")
            Faults.shared.report(.voiceNotPlayed, data.isEmpty ? "walkie empty" : "walkie queue full")
            return
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)) else {
            logger.logAudioError(NSError(domain: "AudioManager", code: -2, userInfo: [NSLocalizedDescriptionKey: "Impossibile creare buffer audio"]), context: "Creazione buffer per riproduzione")
            return
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        data.withUnsafeBytes { bytes in
            guard let src = bytes.bindMemory(to: Float32.self).baseAddress,
                  let dst = buffer.floatChannelData?[0] else { return }
            dst.update(from: src, count: frameCount)
        }

        LastVoice.shared.stop()
        spegnimento?.cancel()
        framesInCoda += frameCount
        vociInCoda.append(talker)
        if vociInCoda.count == 1, let talker { onTalker?(talker) }
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                // Un player gia' sostituito (cambio di frequenza) non conta piu'.
                guard let self, self.playbackPlayerNode === player else { return }
                self.framesInCoda = max(0, self.framesInCoda - frameCount)
                let finita = self.vociInCoda.isEmpty ? nil : self.vociInCoda.removeFirst()
                if let prossima = self.vociInCoda.first ?? nil, prossima != finita { self.onTalker?(prossima) }
                if self.framesInCoda == 0 { self.programmaSpegnimento() }
            }
        }
        logger.logAudioDebug("In coda \(frameCount) frames, in attesa \(framesInCoda)")

        guard !player.isPlaying else { return }
        if Double(framesInCoda) / sampleRate >= Coda.preroll {
            avvioRitardato?.cancel()
            avvioRitardato = nil
            player.playIfRunning()
        } else if avvioRitardato == nil {
            let avvio = DispatchWorkItem { [weak self] in
                self?.avvioRitardato = nil
                if self?.playbackPlayerNode === player, !player.isPlaying { player.playIfRunning() }
            }
            avvioRitardato = avvio
            DispatchQueue.main.asyncAfter(deadline: .now() + Coda.attesaPreroll, execute: avvio)
        }
    }

    /// Engine e player da riusare; si rifanno solo se la frequenza della
    /// sessione e' cambiata (cuffie Bluetooth) o se il sistema li ha fermati.
    private func preparaRiproduzione(sampleRate: Double) -> AVAudioPlayerNode? {
        if let engine = playbackAudioEngine, let player = playbackPlayerNode,
           engine.isRunning, playbackSampleRate == sampleRate {
            return player
        }
        stopCurrentPlayback()

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                         channels: 1, interleaved: false) else { return nil }
        engine.attach(player)
        // Inserisce l'Equalizer Pro in catena se presente.
        EqualizerManager.shared.attach(to: engine)
        if let eq = EqualizerManager.shared.audioUnitEQ {
            engine.connect(player, to: eq, format: format)
            engine.connect(eq, to: engine.mainMixerNode, format: format)
        } else {
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
        // Muto nel simulatore, come LivePlayer.
        #if targetEnvironment(simulator)
        engine.mainMixerNode.outputVolume = 0
        #endif
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
        } catch {
            logger.logAudioError(error, context: "Avvio engine di riproduzione")
            Faults.shared.report(.voiceNotPlayed, "walkie engine", error)
            return nil
        }
        playbackAudioEngine = engine
        playbackPlayerNode = player
        playbackSampleRate = sampleRate
        return player
    }

    private func programmaSpegnimento() {
        spegnimento?.cancel()
        let lavoro = DispatchWorkItem { [weak self] in
            guard let self, self.framesInCoda == 0 else { return }
            self.stopCurrentPlayback()
            self.logger.logAudioDebug("Riproduzione audio completata")
        }
        spegnimento = lavoro
        DispatchQueue.main.asyncAfter(deadline: .now() + Coda.spegniDopo, execute: lavoro)
    }

    /// Una telefonata o le cuffie staccate fermano l'engine senza chiudere i buffer: la voce risulterebbe
    /// in corso per sempre, con il nome di chi parla sullo schermo.
    func chiudiSeFerma() {
        guard isSounding, avvioRitardato == nil,
              !(playbackAudioEngine?.isRunning == true && playbackPlayerNode?.isPlaying == true) else { return }
        logger.logAudioWarning("Riproduzione fermata dal sistema: coda svuotata")
        stopCurrentPlayback()
    }

    /// Un messaggio dura anche due minuti: spento il walkie o cambiato canale non deve continuare.
    func taci() { DispatchQueue.main.async { self.stopCurrentPlayback() } }

    private func stopCurrentPlayback() {
        avvioRitardato?.cancel()
        avvioRitardato = nil
        spegnimento?.cancel()
        spegnimento = nil
        // Prima si stacca il player, poi lo si ferma: le completion che scattano
        // con lo stop vedono che non e' piu' quello corrente e non toccano niente.
        let player = playbackPlayerNode
        let engine = playbackAudioEngine
        playbackPlayerNode = nil
        playbackAudioEngine = nil
        playbackSampleRate = 0
        framesInCoda = 0
        vociInCoda.removeAll()
        player?.stop()
        engine?.stop()
    }

}