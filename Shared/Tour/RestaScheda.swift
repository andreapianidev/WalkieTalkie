//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - RestaScheda.swift
//  Talky (iOS e Mac)
//
//  La scheda dell'offerta per chi sta lasciando Talky Pro. I prezzi vengono
//  tutti da StoreKit: l'offerta e il prezzo pieno a cui si rinnova dopo.

import SwiftUI

struct RestaScheda: View {
    @ObservedObject var offerta: RestaOfferta

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(.tint)
                .padding(.top, 8)

            Text(titolo)
                .font(.title2.bold())
                .multilineTextAlignment(.center)

            Text(String(format: RestaOfferta.testo(chiaveCorpo), offerta.prezzoOfferta, prezzoPieno))
                .font(.body)
                .multilineTextAlignment(.center)

            if offerta.daSettimanale {
                Text(RestaOfferta.testo("resta.from_weekly"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if let errore = offerta.errore {
                Text(errore)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 10) {
                Button {
                    Task { await offerta.accetta() }
                } label: {
                    ZStack {
                        Text(RestaOfferta.testo(offerta.proposta?.tipo == "winback" ? "resta.accept.winback" : "resta.accept"))
                            .opacity(offerta.inCorso ? 0 : 1)
                        if offerta.inCorso { ProgressView() }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(offerta.inCorso)

                Button(RestaOfferta.testo("resta.decline")) { offerta.rifiuta() }
                    .buttonStyle(.borderless)
                    .disabled(offerta.inCorso)
            }

            Text(String(format: RestaOfferta.testo("resta.note"), prezzoPieno))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        #if os(macOS)
        .frame(width: 420)
        #endif
        .interactiveDismissDisabled(offerta.inCorso)
    }

    private var titolo: String {
        switch offerta.proposta {
        case .resta(let scade):
            String(format: RestaOfferta.testo("resta.title"), scade.formatted(date: .long, time: .omitted))
        case .torna, nil:
            RestaOfferta.testo("resta.title.winback")
        }
    }

    private var prezzoPieno: String { offerta.prezzoPieno }

    /// "Resta a meta' prezzo" ha senso solo per chi e' ancora abbonato.
    private var chiaveCorpo: String {
        if case .torna = offerta.proposta { return "resta.body.winback" }
        return "resta.body"
    }
}
