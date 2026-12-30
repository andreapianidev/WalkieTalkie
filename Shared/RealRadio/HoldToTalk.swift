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
    @State private var pressed = false

    #if os(macOS)
    @GestureState private var held = false
    private static let away = NSApplication.didResignActiveNotification
    #else
    private static let away = UIApplication.willResignActiveNotification
    #endif

    func body(content: Content) -> some View {
        content
            #if os(macOS)
            .gesture(DragGesture(minimumDistance: 0).updating($held) { _, state, _ in state = true },
                     including: enabled ? .all : .subviews)
            .onChange(of: held) { isHeld in
                if isHeld { press() } else { release() }
            }
            #else
            .overlay(FingerDown(enabled: enabled, onDown: press, onUp: release))
            #endif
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

#if !os(macOS)
/// iOS consegna i gesti di SwiftUI solo dopo aver escluso i suoi ("System gesture gate timed out"): il tasto partiva
/// 0,8 secondi dopo il dito, e l'inizio della frase si perdeva (30/12/2026, iPhone vero). Un riconoscitore UIKit non aspetta.
private struct FingerDown: UIViewRepresentable {
    let enabled: Bool
    let onDown: () -> Void
    let onUp: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> RoundView {
        let view = RoundView()
        let touch = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.changed))
        touch.minimumPressDuration = 0
        view.addGestureRecognizer(touch)
        return view
    }

    func updateUIView(_ view: RoundView, context: Context) {
        context.coordinator.onDown = onDown
        context.coordinator.onUp = onUp
        view.isUserInteractionEnabled = enabled
    }

    final class Coordinator: NSObject {
        var onDown: () -> Void = {}
        var onUp: () -> Void = {}

        @objc func changed(_ touch: UILongPressGestureRecognizer) {
            switch touch.state {
            case .began: onDown()
            case .ended, .cancelled, .failed: onUp()
            default: break
            }
        }
    }

    /// I tasti sono tondi: negli angoli il dito resta di chi sta sotto.
    final class RoundView: UIView {
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            hypot(point.x - bounds.midX, point.y - bounds.midY) <= min(bounds.width, bounds.height) / 2
        }
    }
}
#endif
#endif
