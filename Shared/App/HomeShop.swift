//creato da Andrea Piani - 01/01/27 - https://www.andreapiani.com - HomeShop.swift
//  Talky (iOS e Mac)
//
//  Di quale paese e' l'App Store di chi usa Talky. In Cina continentale un'app
//  con stanze in cui parlano degli sconosciuti va prima fatta valutare alle
//  autorita': su quello Store le stanze e i canali POC non ci sono. Walkie fra
//  telefoni vicini, CB, onde corte e radio restano. Hong Kong, Macao e Taiwan
//  hanno Store loro e non cambiano.

import Combine
import Foundation
import StoreKit

@MainActor
final class HomeShop: ObservableObject {
    static let shared = HomeShop()

    @Published private(set) var roomsOpen: Bool

    private static let countryKey = "home_shop_country"
    private let defaults: UserDefaults
    private var listener: Task<Void, Never>?

    /// Finche' l'App Store non ha risposto una volta vale la regione del dispositivo.
    init(defaults: UserDefaults = .standard, region: String? = (Locale.current as NSLocale).countryCode) {
        self.defaults = defaults
        roomsOpen = defaults.string(forKey: Self.countryKey).map { $0 != "CHN" } ?? (region != "CN")
    }

    func follow() {
        guard listener == nil else { return }
        #if DEBUG
        // `-shopCountry CHN`: come se l'Apple Account fosse di quel paese, per le prove.
        if let country = UserDefaults.standard.string(forKey: "shopCountry") {
            roomsOpen = country != "CHN"
            return
        }
        #endif
        listener = Task { [weak self] in
            self?.take(country: await Storefront.current?.countryCode)
            for await shop in Storefront.updates { self?.take(country: shop.countryCode) }
        }
    }

    /// Senza risposta, per esempio senza rete, resta quello che si sapeva.
    func take(country: String?) {
        guard let country else { return }
        defaults.set(country, forKey: Self.countryKey)
        if roomsOpen != (country != "CHN") { roomsOpen.toggle() }
    }

    /// La chiave del testo da mostrare: dove le stanze non ci sono, la versione che non le nomina.
    func key(_ key: String) -> String { roomsOpen ? key : key + ".norooms" }
}
