//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - RoomGuide.swift
//  Talky (iOS e Mac)
//
//  Chi apre una stanza vedeva un codice e un tasto, e parlava da solo. Finche'
//  dentro non c'e' nessun altro qui ci sono i passi: manda l'invito, aspetta
//  che entrino, tieni premuto. Prende il posto delle letture della radio.

import SwiftUI

@available(iOS 16.0, macOS 13.0, *)
struct RoomGuide: View {
    let room: TalkyRoom
    /// Un Apple Watch accoppiato con Talky: si dice anche come si parla da li'.
    let hasWatch: Bool
    let ink: Color
    let accent: Color
    /// Il testo sopra `accent`.
    let onAccent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Tour.text("guide_title"))
                .font(.headline)
            step(1, Tour.text("guide_invite"))
            ShareLink(item: Self.invite(room)) {
                Label(Tour.text("guide_send"), systemImage: "square.and.arrow.up")
                    .font(.body.weight(.semibold))
                    .foregroundColor(onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(accent))
            }
            .buttonStyle(.plain)
            step(2, Tour.text("guide_join"))
            step(3, Tour.text("guide_talk"))
            if hasWatch {
                row(Tour.text("guide_watch")) { Image(systemName: "applewatch") }
            }
        }
        .foregroundColor(ink)
        .padding(16)
        .frame(maxWidth: 480, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(ink.opacity(0.08)))
        // Lo schermo della radio sta sempre da sinistra a destra, questi testi no.
        .readingDirection()
    }

    static func invite(_ room: TalkyRoom) -> String {
        String(format: Tour.text("guide_invite_text"), room.page.absoluteString, room.display)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        row(text) { Text("\(number)").font(.subheadline.weight(.bold).monospacedDigit()) }
    }

    private func row(_ text: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            mark().frame(width: 22)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Dentro lo schermo della radio, sempre da sinistra a destra, le frasi seguono la lingua.
    func readingDirection() -> some View {
        environment(\.layoutDirection, Bundle.main.preferredLocalizations.first == "ar" ? .rightToLeft : .leftToRight)
    }
}
