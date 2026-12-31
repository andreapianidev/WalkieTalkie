import AVFoundation
import Foundation

final class Box: @unchecked Sendable { var got: [(Fault, String, Int)] = [] }
var bad = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "OK  \(what)" : "NO  \(what)"); if !ok { bad += 1 } }
func fresh() -> (Faults, Box) {
    let f = Faults(), box = Box()
    f.deliver { box.got.append(($0, $1, $2)) }
    return (f, box)
}

let start = Date()
do {
    let (f, box) = fresh()
    f.report(.radioFailed, "A", now: start)
    f.report(.radioFailed, "A", now: start + 599)
    f.report(.radioFailed, "B", now: start)
    f.report(.radioFailed, "A", now: start + 600)
    check(box.got.map(\.1) == ["A", "B", "A"], "lo stesso guasto una volta ogni dieci minuti")
}
do {
    let (f, box) = fresh()
    f.set(online: false)
    f.report(.radioSilent, "A", now: start)
    f.report(.voiceNotSent, "talky1", now: start)
    f.set(online: true)
    f.report(.radioSilent, "A", now: start + 1)
    check(box.got.map(\.0) == [.voiceNotSent, .radioSilent], "senza rete la radio non ha colpa, il walkie si'")
}
do {
    let (f, box) = fresh()
    for n in 0 ..< 100 { f.report(.micFailed, "\(n)", now: start) }
    check(box.got.count == Faults.perLaunch, "tetto per ogni avvio")
}
do {
    let (f, box) = fresh()
    let offline = NSError(domain: AVFoundationErrorDomain, code: -11800,
                          userInfo: [NSUnderlyingErrorKey: NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)])
    f.report(.radioFailed, "A", offline, now: start)
    f.report(.micFailed, "walkie", NSError(domain: "com.apple.coreaudio.avfaudio", code: 561017449), now: start)
    f.report(.purchaseFailed, "Pro", NSError(domain: "SKErrorDomain", code: 2), now: start)
    check(box.got.isEmpty, "telefono senza rete, telefonata e acquisto annullato non sono guasti")
    let gone = NSError(domain: AVFoundationErrorDomain, code: -11800,
                       userInfo: [NSUnderlyingErrorKey: NSError(domain: NSURLErrorDomain, code: NSURLErrorBadServerResponse)])
    f.report(.radioFailed, "A", gone, now: start)
    check(box.got.count == 1 && box.got[0].2 == NSURLErrorBadServerResponse, "arriva la causa vera, non l'involucro di AVFoundation")
}
check(Faults.isDead(Data()) && Faults.isDead(Data(count: 96_000)), "microfono muto riconosciuto")
check(!Faults.isDead(Data(count: 96_000) + Data([1])), "una voce non e' un microfono muto")
do {
    var air = DeadAir()
    let pause = (0 ..< 29).filter { _ in air.passes(peak: 0.0001, seconds: 1) }.count
    let song = air.passes(peak: 0.1, seconds: 1)
    let dead = (0 ..< 90).filter { _ in air.passes(peak: 0.0001, seconds: 1) }.count
    check(pause == 0 && !song && dead == 1, "radio che trasmette silenzio: detto una volta, mai per una pausa fra due brani")
}
exit(bad == 0 ? 0 : 1)
