//  Le stesse regole di ClosedDoorsTest.kt, sul codice di iPhone e Mac.
import Foundation

var storti = 0
func vale(_ cosa: String, _ ok: Bool) {
    print("\(ok ? "OK " : "NO ") \(cosa)")
    if !ok { storti += 1 }
}

var saved = ClosedDoors.adding("a:1", to: [:], today: 100)
vale("iPhone: resta fuori fino al trentesimo giorno", ClosedDoors.closed(saved, today: 129) == ["a:1"])
vale("iPhone: poi si riprova", ClosedDoors.closed(saved, today: 130).isEmpty)
saved = ClosedDoors.adding("b:1", to: saved, today: 120)
saved = ClosedDoors.adding("b:1", to: saved, today: 140)
vale("iPhone: un secondo rifiuto ricomincia il conto, i vecchi si buttano", saved == ["b:1": 140])
exit(storti == 0 ? 0 : 1)
