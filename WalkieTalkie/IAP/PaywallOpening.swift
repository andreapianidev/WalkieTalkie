//creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - PaywallOpening.swift
//  Talky

/// Un paywall da aprire e chi l'ha chiesto, insieme.
///
/// Con `isPresented` e il trigger in un secondo `@State`, SwiftUI apriva la
/// pagina con il trigger di prima: `PaywallTriggerManager` non riconosceva la
/// conferma, la dava per fallita e riapriva il paywall pochi secondi dopo che
/// l'utente l'aveva chiuso. Un valore solo, passato con `item`, non si separa.
struct PaywallOpening: Identifiable {
    let trigger: String
    /// La comodita' dell'ascolto dal vivo che si stava toccando, se e' quella.
    var feature: String?
    var id: String { trigger }
}
