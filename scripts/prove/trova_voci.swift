//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - trova_voci.swift
//  Sull'aria vera, col codice dell'app: da ogni zona cerca qualcuno che parla,
//  dice in quanti secondi arriva la voce e registra dodici secondi di ascolto.
//    [ONDE=cb] trova_voci <cartella> [zona ...]
import Foundation

@main struct Prova {
    static let zones: [(String, Double, Double)] = [
        ("italia", 45.5, 9.2), ("canarie", 28.7, -17.9), ("londra", 51.5, -0.1), ("berlino", 52.5, 13.4), ("newyork", 40.7, -74),
        ("california", 37.4, -122), ("brasile", -23.5, -46.6), ("giappone", 35.7, 139.7), ("sydney", -33.9, 151.2), ("india", 19, 72.8)]

    static func main() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        let dir = CommandLine.arguments[1], wanted = CommandLine.arguments.dropFirst(2)
        let list = ((try? await KiwiDirectory.fetch()) ?? []).filter { $0.freeSlots > 0 }
        print("ricevitori liberi", list.count)
        var ok = 0, tried = 0
        // Una zona alla volta: e' quello che fa un telefono, e i ricevitori
        // accettano pochi collegamenti dallo stesso indirizzo.
        for (name, lat, lon) in zones where wanted.isEmpty || wanted.contains(name) {
            tried += 1
            func near(_ a: Double, _ b: Double) -> [KiwiReceiver] {
                list.sorted { $0.distance(toLatitude: a, longitude: b) < $1.distance(toLatitude: a, longitude: b) }
            }
            let here = Array(near(lat, lon).prefix(6))
            let cb = ProcessInfo.processInfo.environment["ONDE"] == "cb"
            let far = [(51.0, 9.0), (38, -5), (36, -82)].flatMap { near($0.0, $0.1).prefix(2) }
            let close = Array(near(lat, lon).prefix(10))
            let waves = cb ? [Array(close.prefix(5)), Array(close.suffix(5)), far.filter { !close.contains($0) }]
                : [Array(here.prefix(3)), Array(here.suffix(3)), Array(near(48, 9).prefix(2)) + Array(near(40, -76).prefix(1))]
            let t0 = Date()
            guard let found = await VoiceHunt.find(on: cb ? .citizens : .amateur, among: waves, skipping: [], watch: { _, _, _ in }) else {
                print(name, "NESSUNA VOCE dopo", Int(Date().timeIntervalSince(t0)), "s")
                continue
            }
            ok += 1
            let r = found.line.listener.receiver
            print(name, String(format: "%.1f s", Date().timeIntervalSince(t0)), found.tuning.megahertzText, found.tuning.emission.rawValue, CitizensBand.channel(at: found.tuning.hz).map { "CH \($0)" } ?? "",
                  Int(r.distance(toLatitude: lat, longitude: lon)), "km", r.location)
            let tape = Task { () -> ([Float], Double) in
                var pcm: [Float] = [], rate = 12_000.0
                for await chunk in found.line.audio {
                    pcm += chunk.samples
                    rate = chunk.sampleRate
                    if Double(pcm.count) > rate * 12 { break }
                }
                return (pcm, rate)
            }
            await found.line.adopt(zoom: 10)
            Task { try? await Task.sleep(for: .seconds(16)); await found.line.listener.disconnect() }
            let (pcm, rate) = await tape.value
            await found.line.listener.disconnect()
            save(pcm, rate, "\(dir)/\(name).wav")
        }
        print("trovate", ok, "su", tried)
    }

    static func save(_ samples: [Float], _ rate: Double, _ path: String) {
        let pcm = samples.map { Int16(max(-1, min(1, $0)) * 32_000) }
        var out = Data("RIFF".utf8)
        func put(_ v: Int, _ bytes: Int) { for k in 0 ..< bytes { out.append(UInt8((v >> (8 * k)) & 255)) } }
        put(36 + pcm.count * 2, 4); out.append(Data("WAVEfmt ".utf8)); put(16, 4); put(1, 2); put(1, 2)
        put(Int(rate), 4); put(Int(rate) * 2, 4); put(2, 2); put(16, 2); out.append(Data("data".utf8)); put(pcm.count * 2, 4)
        pcm.withUnsafeBytes { out.append(contentsOf: $0) }
        try? out.write(to: URL(fileURLWithPath: path))
    }
}
