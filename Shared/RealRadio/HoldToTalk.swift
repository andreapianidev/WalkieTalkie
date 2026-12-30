//creato da Andrea Piani - 30/12/26 - https://www.andreapiani.com - HoldToTalk.swift
//  WalkieTalkie / macTalky

#if !os(watchOS)
import SwiftUI

extension View {
    /// Si parla finche' il dito (o il mouse) tiene premuto.
    func holdToTalk(enabled: Bool = true, onPress: @escaping () -> Void, onRelease: @escaping () -> Void) -> some View {
        modifier(HoldToTalk(enabled: enabled, onPress: onPress, onRelease: onRelease))
    }
}

/// `onEnded` non arriva se il sistema annulla il tocco: una finestra di permesso,
/// il Centro di Controllo, una chiamata. Con solo quello il microfono restava
/// aperto a dito alzato (30/12/2026, un minuto oltre il rilascio su iPhone vero).
/// `@GestureState` torna indietro anche allora, e chi esce dall'app chiude il messaggio.
private struct HoldToTalk: ViewModifier {
    let enabled: Bool
    let onPress: () -> Void
    let onRelease: () -> Void
    @GestureState private var held = false
    @State private var pressed = false

    #if os(macOS)
    private static let away = NSApplication.didResignActiveNotification
    #else
    private static let away = UIApplication.willResignActiveNotification
    #endif

    func body(content: Content) -> some View {
        content
            .gesture(DragGesture(minimumDistance: 0).updating($held) { _, state, _ in state = true },
                     including: enabled ? .all : .subviews)
            .onChange(of: held) { isHeld in
                if isHeld { press() } else { release() }
            }
            .onChange(of: enabled) { isEnabled in
                if !isEnabled { release() }
            }
            .onReceive(NotificationCenter.default.publisher(for: Self.away)) { _ in release() }
            .onDisappear(perform: release)
    }

    private func press() {
        guard enabled, !pressed else { return }
        pressed = true
        onPress()
    }

    private func release() {
        guard pressed else { return }
        pressed = false
        onRelease()
    }
}
#endif
