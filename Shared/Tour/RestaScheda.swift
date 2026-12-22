//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - RestaScheda.swift
//  Talky (iOS e Mac)
//
//  La scheda dell'offerta per chi sta lasciando Talky Pro. I prezzi vengono
//  tutti da StoreKit: l'offerta e il prezzo pieno a cui si rinnova dopo.

import SwiftUI

struct RestaScheda: View {
    @ObservedObject var offerta: RestaOfferta
    #if os(iOS)
    @State private var scrive = false
    #endif

    /// Dove comincia a scrivere il TextEditor: su iPhone ha 8 punti suoi in cima.
    #if os(macOS)
    private static let rientro: CGFloat = 4
    #else
    private static let rientro: CGFloat = 12
    #endif

    var body: some View {
        Group {
            switch offerta.passo {
            case .offerta: VStack(spacing: 18) { proposta }.padding(24)
            case .motivo: ScrollView { VStack(spacing: 16) { domanda }.padding(24) }
            case .grazie: VStack(spacing: 18) { grazie }.padding(24)
            }
        }
        #if os(macOS)
        .frame(width: 420)
        .frame(minHeight: offerta.passo == .motivo ? 560 : nil)
        #endif
        #if os(iOS)
        .contactMail(isPresented: $scrive, subject: oggetto, note: offerta.messaggio) { offerta.motivoInviato() }
        #endif
        .interactiveDismissDisabled(offerta.inCorso)
    }

    private var oggetto: String {
        #if os(macOS)
        "Talky Pro, \(RestaOfferta.testo("resta.why.title"))"
        #else
        "Talky Pro \(Contact.appVersion): \(RestaOfferta.testo("resta.why.title"))"
        #endif
    }

    private func invia() {
        #if os(macOS)
        if NSWorkspace.shared.open(SettingsPane.mailURL(topic: oggetto, note: offerta.messaggio)) {
            offerta.motivoInviato()
        }
        #else
        scrive = true
        #endif
    }

    @ViewBuilder private var proposta: some View {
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

        errore

        VStack(spacing: 10) {
            Button {
                Task { await offerta.accetta() }
            } label: {
                etichetta(offerta.proposta?.tipo == "winback" ? "resta.accept.winback" : "resta.accept")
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

    @ViewBuilder private var domanda: some View {
        Text(RestaOfferta.testo("resta.why.title"))
            .font(.title2.bold())
            .multilineTextAlignment(.center)
            .padding(.top, 8)
        Text(RestaOfferta.testo("resta.why.subtitle"))
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

        VStack(spacing: 8) {
            ForEach(Resta.Motivo.allCases) { risposta($0) }
        }

        ZStack(alignment: .topLeading) {
            TextEditor(text: $offerta.racconto)
                .frame(height: 84)
                .padding(4)
            if offerta.racconto.isEmpty {
                Text(RestaOfferta.testo("resta.why.placeholder"))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, Self.rientro)
                    .allowsHitTesting(false)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary.opacity(0.4)))

        VStack(spacing: 10) {
            Button(action: invia) {
                etichetta("resta.why.send")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!Resta.inviabile(offerta.motivo, testo: offerta.racconto))

            Button(RestaOfferta.testo("resta.why.skip")) { offerta.chiudi() }
                .buttonStyle(.borderless)
        }

        Text(RestaOfferta.testo("resta.why.note"))
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    private func risposta(_ motivo: Resta.Motivo) -> some View {
        let scelto = offerta.motivo == motivo
        return Button { offerta.motivo = motivo } label: {
            HStack {
                Text(RestaOfferta.testo(motivo.chiave))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: scelto ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(scelto ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            }
            .padding(12)
            .contentShape(Rectangle())
            .overlay(RoundedRectangle(cornerRadius: 10)
                .stroke(scelto ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.4))))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(scelto ? .isSelected : [])
    }

    @ViewBuilder private var grazie: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 40, weight: .semibold))
            .foregroundStyle(.tint)
        Text(RestaOfferta.testo("resta.why.thanks"))
            .font(.title3.bold())
            .multilineTextAlignment(.center)
            .task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                offerta.chiudi()
            }
    }

    @ViewBuilder private var errore: some View {
        if let errore = offerta.errore {
            Text(errore)
                .font(.callout)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        }
    }

    /// Il testo del tasto principale, con la rotella mentre si aspetta.
    private func etichetta(_ chiave: String) -> some View {
        ZStack {
            Text(RestaOfferta.testo(chiave)).opacity(offerta.inCorso ? 0 : 1)
            if offerta.inCorso { ProgressView() }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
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
