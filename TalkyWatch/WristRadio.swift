//creato da Andrea Piani - 12/11/26 - https://www.andreapiani.com - WristRadio.swift
//  TalkyWatch
//
//  La radio che suona sul Watch, senza l'iPhone. watchOS lascia suonare uno
//  stream solo in audio "long form", cioe' su cuffie o altoparlanti
//  Bluetooth: se non ce ne sono, il sistema propone di collegarle.

import AVFoundation
import Combine
import MediaPlayer

final class WristRadio: ObservableObject {
    enum Phase: Equatable {
        case off, connecting, playing
        case failed(String)
    }

    @Published private(set) var station: WristStation?
    @Published private(set) var phase: Phase = .off

    private var player: AVPlayer?
    private var watchers: Set<AnyCancellable> = []
    private var silence: Task<Void, Never>?
    /// Due tocchi sulla stessa stazione mentre si scelgono le cuffie: suona solo l'ultimo.
    private var attempt = 0

    func play(_ next: WristStation) async {
        stop()
        let mine = attempt
        station = next
        phase = .connecting
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio)
            let ready = try await session.activate(options: [])
            guard mine == attempt else { return }
            guard ready else {
                phase = .failed("wr_headphones".wrist)
                return
            }
        } catch {
            guard mine == attempt else { return }
            phase = .failed("wr_headphones".wrist)
            return
        }
        guard let url = URL(string: next.url) else { return fail(.radioFailed, next, nil) }

        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        self.player = player
        #if targetEnvironment(simulator)
        player.isMuted = true
        #endif
        player.publisher(for: \.timeControlStatus)
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                guard let self, self.attempt == mine else { return }
                switch status {
                case .playing:
                    self.silence?.cancel()
                    self.phase = .playing
                case .waitingToPlayAtSpecifiedRate:
                    self.phase = .connecting
                    self.waitForSound(next)
                default:
                    self.silence?.cancel()
                }
            }
            .store(in: &watchers)
        item.publisher(for: \.status)
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                guard let self, self.attempt == mine, status == .failed else { return }
                self.fail(.radioFailed, next, self.player?.currentItem?.error)
            }
            .store(in: &watchers)
        NotificationCenter.default.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification, object: item)
            .receive(on: RunLoop.main)
            .sink { [weak self] note in
                guard let self, self.attempt == mine else { return }
                self.fail(.radioStopped, next, note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)
            }
            .store(in: &watchers)
        // Finita la telefonata o Siri la radio riprende, se il sistema lo consente.
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] note in
                guard let self, self.attempt == mine,
                      note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue else { return }
                let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
                if options.contains(.shouldResume) { self.player?.play() } else { self.stop() }
            }
            .store(in: &watchers)
        player.play()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: next.name,
            MPMediaItemPropertyArtist: "\(next.flag) \(next.place)",
            MPNowPlayingInfoPropertyIsLiveStream: true,
        ]
    }

    /// Nessun errore ma nemmeno un suono: dopo un po' si dice, invece di "Collegamento" per sempre.
    private func waitForSound(_ next: WristStation) {
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Faults.patience))
            guard !Task.isCancelled else { return }
            self?.fail(.radioSilent, next, nil)
        }
    }

    private func fail(_ fault: Fault, _ next: WristStation, _ error: Error?) {
        Faults.shared.report(fault, next.name, error)
        letGo()
        phase = .failed("wr_cant_play".wrist)
    }

    private func letGo() {
        attempt += 1
        silence?.cancel()
        watchers = []
        player?.pause()
        player = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func stop() {
        letGo()
        station = nil
        phase = .off
    }
}
