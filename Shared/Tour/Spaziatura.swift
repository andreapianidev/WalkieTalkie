//creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - Spaziatura.swift
//  Talky (iOS e Mac)
//
//  Lo spazio fra le lettere delle etichette da apparato radio. In arabo le
//  lettere di una parola si toccano: spaziarle le stacca e la parola non si
//  legge piu', quindi li' resta a zero.

import SwiftUI

private let arabo = Bundle.main.preferredLocalizations.first?.hasPrefix("ar") == true

extension Text {
    func spaziata(_ punti: CGFloat) -> Text { kerning(arabo ? 0 : punti) }
}

#if os(macOS)
extension View {
    func spaziata(_ punti: CGFloat) -> some View { kerning(arabo ? 0 : punti) }
}
#endif
