//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - Resta.swift
//  Talky (iOS e Mac)
//
//  Chi ha spento il rinnovo di Talky Pro, o lo ha lasciato scadere, riceve una
//  volta sola una proposta: l'annuale a meta' prezzo per un anno. Con il
//  rinnovo spento e' l'offerta promozionale `talky_resta_50`, firmata dal
//  nostro server perche' la chiave In-App Purchase non puo' stare nell'app;
//  ad abbonamento scaduto e' la win-back `talky_winback_50`, che Apple propone
//  solo a chi ne ha diritto e non chiede firme.
//
//  Chi risponde "No, grazie" trova nella stessa scheda una domanda: perche' se
//  ne va. La risposta parte dalla sua mail, come i moduli di "Scrivimi".
//
//  Quando proporla lo decide `Resta` (RestaRegole.swift), provato senza
//  StoreKit; qui si legge lo stato dell'abbonamento e si compra.

import Combine
import Foundation
import StoreKit

/// Lo stato dell'offerta per la scheda, e l'acquisto.
@MainActor
final class RestaOfferta: ObservableObject {
    static let shared = RestaOfferta()

    static let prodotto = "ProAnnualWT"
    static let promozione = "talky_resta_50"
    static let ritorno = "talky_winback_50"
    private static let firma = URL(string: "https://tmegnbbibjcipquzlxgc.supabase.co/functions/v1/firma-offerta-app")!
    private static let chiaveMemoria = "resta_memoria"

    /// Eventi Firebase su iPhone; sul Mac, senza Firebase, non fa niente.
    static var registra: (String, [String: Any]) -> Void = { _, _ in }

    /// L'incasso per Firebase, che da solo non vede gli acquisti di StoreKit 2.
    static var registraAcquisto: (Transaction) -> Void = { _ in }

    enum Passo { case offerta, motivo, grazie }

    @Published var proposta: Resta.Proposta?
    @Published private(set) var passo = Passo.offerta
    @Published var motivo: Resta.Motivo?
    @Published var racconto = ""
    @Published private(set) var annuale: Product?
    @Published private(set) var prezzoOfferta = ""
    /// Il prezzo a cui l'annuale si rinnova dopo il primo anno.
    @Published private(set) var prezzoPieno = ""
    @Published private(set) var daSettimanale = false
    @Published private(set) var inCorso = false
    @Published var errore: String?

    private var memoria: Resta.Memoria

    private init() {
        memoria = UserDefaults.standard.data(forKey: Self.chiaveMemoria)
            .flatMap { try? JSONDecoder().decode(Resta.Memoria.self, from: $0) } ?? Resta.Memoria()
    }

    /// All'avvio e al rientro in primo piano. `occupato` si rilegge al momento
    /// di mostrare, perche' fra lettura dello stato e scheda passano secondi.
    func controlla(perSempre: Bool, primaSessione: Bool, occupato: @escaping () -> Bool) async {
        // Con un'altra scheda aperta non si consuma il controllo del giorno:
        // si riprova al prossimo rientro.
        guard proposta == nil, !perSempre, !primaSessione, !occupato(),
              Resta.daControllare(memoria, ora: Date()) else { return }
        guard let annuale = try? await Product.products(for: [Self.prodotto]).first,
              let stati = try? await annuale.subscription?.status else { return }
        memoria.controllo = Date()
        salva()

        let (stato, settimanale) = Self.stato(stati)
        guard let trovata = Resta.proposta(stato, perSempre: perSempre, primaSessione: primaSessione,
                                           occupato: occupato(), memoria: memoria, ora: Date()),
              let prezzo = prezzo(di: trovata, in: annuale) else { return }
        self.annuale = annuale
        prezzoOfferta = prezzo
        prezzoPieno = annuale.displayPrice
        daSettimanale = settimanale
        errore = nil
        passo = .offerta
        motivo = nil
        racconto = ""
        proposta = trovata
        memoria.mostrata = Date()
        salva()
        Self.registra("retention_offer_shown", ["kind": trovata.tipo])
    }

    /// "No, grazie": per questa scadenza l'offerta non torna piu', e la scheda
    /// passa alla domanda.
    func rifiuta() {
        guard let proposta, passo == .offerta else { return }
        memoria.rifiutate.append(proposta.chiave)
        salva()
        Self.registra("retention_offer_dismissed", ["kind": proposta.tipo])
        errore = nil
        passo = .motivo
    }

    /// Scheda chiusa, a qualunque passo. Trascinarla via sull'offerta vale come
    /// un rifiuto.
    func chiudi() {
        rifiuta()
        proposta = nil
    }

    /// Il motivo da mandare ad Andrea, come nei moduli di "Scrivimi": la scelta,
    /// il racconto se c'e', e la sigla del motivo leggibile in ogni lingua.
    var messaggio: String {
        guard let proposta, let motivo else { return "" }
        let scelta = Self.testo(motivo.chiave)
        let testo = Resta.ripulisci(racconto)
        let piano = daSettimanale ? "weekly" : "yearly"
        return (testo.isEmpty ? scelta : "\(scelta)\n\n\(testo)") + "\n\n[\(motivo.rawValue), \(piano), \(proposta.tipo)]"
    }

    /// La mail e' partita, o e' passata all'app di posta.
    func motivoInviato() {
        guard let proposta, let motivo else { return }
        Self.registra("retention_reason_sent", ["reason": motivo.rawValue, "kind": proposta.tipo])
        passo = .grazie
    }

    func accetta() async {
        guard let proposta, let annuale, !inCorso else { return }
        inCorso = true
        defer { inCorso = false }
        errore = nil
        Self.registra("retention_offer_accepted", ["kind": proposta.tipo])

        let opzioni: Set<Product.PurchaseOption>
        switch proposta {
        case .resta:
            guard let firmata = await firma() else {
                errore = Self.testo("resta.error.server")
                return
            }
            opzioni = [.promotionalOffer(offerID: Self.promozione, keyID: firmata.keyId, nonce: firmata.nonce,
                                         signature: firmata.signature, timestamp: firmata.timestamp)]
        case .torna:
            guard #available(iOS 18.0, macOS 15.0, *),
                  let offerta = annuale.subscription?.winBackOffers.first(where: { $0.id == Self.ritorno }) else {
                errore = Self.testo("resta.error.buy")
                return
            }
            opzioni = [.winBackOffer(offerta)]
        }

        do {
            switch try await annuale.purchase(options: opzioni) {
            case .success(.verified(let transazione)):
                await IAPManager.shared.record(transazione)
                Self.registraAcquisto(transazione)
                Self.registra("retention_offer_purchased", ["kind": proposta.tipo])
                self.proposta = nil
            case .success(.unverified):
                Self.registra("retention_offer_failed", ["kind": proposta.tipo])
                errore = Self.testo("resta.error.buy")
            case .userCancelled:
                Self.registra("retention_offer_cancelled", ["kind": proposta.tipo])
            case .pending:
                Self.registra("retention_offer_pending", ["kind": proposta.tipo])
                errore = Self.testo("purchase.pending")
            @unknown default:
                break
            }
        } catch {
            Self.registra("retention_offer_failed", ["kind": proposta.tipo])
            errore = Self.testo("resta.error.buy")
        }
    }

    // MARK: - StoreKit

    /// Lo stato di chi usa questo Apple ID nel gruppo Talky Pro. Con piu' stati
    /// (Family Sharing) conta quello comprato da lui: chi lo riceve in
    /// famiglia non paga e non ha niente da rinnovare.
    private static func stato(_ stati: [Product.SubscriptionInfo.Status]) -> (Resta.Stato, settimanale: Bool) {
        var scaduto: (Resta.Stato, Bool)?
        for s in stati {
            guard case .verified(let transazione) = s.transaction,
                  case .verified(let rinnovo) = s.renewalInfo,
                  transazione.ownershipType == .purchased else { continue }
            let settimanale = transazione.productID != prodotto
            switch s.state {
            case .subscribed, .inGracePeriod, .inBillingRetryPeriod:
                guard let fine = transazione.expirationDate else { continue }
                return (rinnovo.willAutoRenew ? .rinnova : .inScadenza(il: fine), settimanale)
            case .expired:
                var winBack = false
                if #available(iOS 18.0, macOS 15.0, *) {
                    winBack = rinnovo.eligibleWinBackOfferIDs.contains(ritorno)
                }
                if let fine = transazione.expirationDate { scaduto = (.scaduto(il: fine, winBack: winBack), settimanale) }
            default:
                continue
            }
        }
        return scaduto ?? (.nessuno, false)
    }

    /// Il prezzo dell'offerta come lo mostra lo Store. Se l'offerta non c'e'
    /// (non ancora attiva, o non per questo utente) la scheda non si apre.
    private func prezzo(di proposta: Resta.Proposta, in annuale: Product) -> String? {
        switch proposta {
        case .resta:
            return annuale.subscription?.promotionalOffers.first { $0.id == Self.promozione }?.displayPrice
        case .torna:
            guard #available(iOS 18.0, macOS 15.0, *) else { return nil }
            return annuale.subscription?.winBackOffers.first { $0.id == Self.ritorno }?.displayPrice
        }
    }

    private struct Firma {
        let keyId: String
        let nonce: UUID
        let signature: Data
        let timestamp: Int
    }

    /// La firma dell'offerta promozionale dal server. Talky non usa
    /// appAccountToken, quindi si manda vuoto.
    private func firma() async -> Firma? {
        var richiesta = URLRequest(url: Self.firma, timeoutInterval: 10)
        richiesta.httpMethod = "POST"
        richiesta.setValue("application/json", forHTTPHeaderField: "Content-Type")
        richiesta.httpBody = try? JSONSerialization.data(withJSONObject: [
            "bundleId": Bundle.main.bundleIdentifier ?? "",
            "productId": Self.prodotto,
            "offerId": Self.promozione,
            "appAccountToken": "",
        ])
        guard let (dati, risposta) = try? await URLSession.shared.data(for: richiesta),
              (risposta as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: dati) as? [String: Any],
              let keyId = json["keyId"] as? String,
              let nonce = (json["nonce"] as? String).flatMap(UUID.init(uuidString:)),
              let signature = (json["signature"] as? String).flatMap({ Data(base64Encoded: $0) }),
              let timestamp = (json["timestamp"] as? NSNumber)?.intValue else { return nil }
        return Firma(keyId: keyId, nonce: nonce, signature: signature, timestamp: timestamp)
    }

    #if DEBUG
    /// `-screenshotResta promo|winback|motivo`: la scheda con prezzi d'esempio, per
    /// vederla e misurarla nel simulatore senza un abbonamento vero.
    func mostraPerProva(_ tipo: String) {
        prezzoOfferta = "9,99 €"
        prezzoPieno = "19,99 €"
        daSettimanale = tipo == "promo"
        proposta = tipo == "winback" ? .torna(scaduto: Date()) : .resta(scade: Date().addingTimeInterval(5 * 86_400))
        if tipo == "motivo" {
            motivo = .rarely
            passo = .motivo
        }
    }
    #endif

    private func salva() {
        UserDefaults.standard.set(try? JSONEncoder().encode(memoria), forKey: Self.chiaveMemoria)
    }

    static func testo(_ chiave: String) -> String {
        Bundle.main.localizedString(forKey: chiave, value: nil, table: "Tour")
    }
}
