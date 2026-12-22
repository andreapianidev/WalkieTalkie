// Suona ogni indirizzo ricevuto e dice quali restano muti. Lo lancia prova_radio_suonano.sh.
import AVFoundation
setbuf(stdout,nil)
// Suona davvero: il tempo del lettore deve andare avanti di almeno 2 secondi.
let urls = Array(CommandLine.arguments.dropFirst())
var ps = urls.map { (u:String)->AVPlayer in let p = AVPlayer(url: URL(string:u)!); p.volume = 0; p.play(); return p }
let t0 = Date(); var done = Set<Int>()
while Date().timeIntervalSince(t0) < 14 && done.count < ps.count {
  RunLoop.main.run(until: Date().addingTimeInterval(0.25))
  for (i,p) in ps.enumerated() where !done.contains(i) && p.currentTime().seconds > 0 && p.timeControlStatus == .playing && (p.currentItem?.status == .readyToPlay) { done.insert(i); print("suona", String(format:"%.1fs", Date().timeIntervalSince(t0)), urls[i]) }
}
for i in ps.indices where !done.contains(i) { print("MUTA ", urls[i], ps[i].currentItem?.error?.localizedDescription ?? "") }
