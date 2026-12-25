//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - guida_prove.swift
//  Le regole della guida al primo collegamento: passo giusto e problema giusto.
import Foundation

@main struct Prova {
    static func main() {
        var errori = 0
        func atteso<T: Equatable>(_ nome: String, _ avuto: T, _ voluto: T) {
            if avuto != voluto { errori += 1 }
            print(avuto == voluto ? "ok" : "ERRORE", nome, avuto == voluto ? "" : "\(avuto) invece di \(voluto)")
        }
        func passo(_ pronto: Bool, _ collegati: Bool, _ incorso: Bool, _ visto: Bool) -> PairingStep {
            .current(otherIsReady: pronto, connected: collegati, joining: incorso, seesSomeone: visto)
        }
        atteso("si parte dall'altro telefono", passo(false, false, false, false), .install)
        atteso("l'altro c'e' gia': si salta l'installazione", passo(false, false, false, true), .search)
        atteso("detto che ce l'ha: si cerca", passo(true, false, false, false), .search)
        atteso("invito in corso", passo(true, false, true, true), .join)
        atteso("collegati: prova della voce", passo(false, true, false, true), .voice)
        atteso("caduto: si torna a cercare", passo(true, false, false, false), .search)

        func problema(_ negata: Bool, _ wifi: Bool, _ bt: Bool?, _ da: TimeInterval) -> PairingObstacle? {
            .first(networkDenied: negata, wifiOn: wifi, bluetoothOn: bt, searching: da)
        }
        atteso("Rete locale prima di tutto", problema(true, false, false, 60), .localNetwork)
        atteso("Wi-Fi spento", problema(false, false, false, 1), .wifiOff)
        atteso("Bluetooth spento", problema(false, true, false, 1), .bluetoothOff)
        atteso("Bluetooth ignoto non si accusa", problema(false, true, nil, 1), nil)
        atteso("appena partita la ricerca niente allarmi", problema(false, true, true, 5), nil)
        atteso("dopo un po' si guarda l'altro telefono", problema(false, true, true, 12), .otherPhone)
        exit(errori == 0 ? 0 : 1)
    }
}
