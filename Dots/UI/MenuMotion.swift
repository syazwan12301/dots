import SwiftUI

// MARK: - Smoke

/// Eats a view away by noise. With Reduce Motion it only fades.
private struct SmokeWipe: ViewModifier, Animatable {
    /// From 0, all there, to 1.
    var gone: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated var animatableData: Double {
        get { gone }
        set { gone = newValue }
    }

    func body(content: Content) -> some View {
        content
            .colorEffect(
                ShaderLibrary.smokeWipe(.boundingRect, .float(gone)), isEnabled: gone > 0 && !reduceMotion)
            .opacity(reduceMotion ? 1 - gone : 1)
    }
}

extension AnyTransition {
    /// The old blows away in `leaving` seconds, and only then the new gathers.
    static func smoke(leaving: Double, coming: Double) -> AnyTransition {
        let smoke = AnyTransition.modifier(active: SmokeWipe(gone: 1), identity: SmokeWipe(gone: 0))
        return .asymmetric(
            insertion: smoke.animation(.easeOut(duration: coming).delay(leaving)),
            removal: smoke.animation(.easeIn(duration: leaving)))
    }
}

// MARK: - From screen to screen

/// Which way the camera is going, for the words that pass it.
final class Passage {
    enum Way {
        case deeper, back
        /// Down into a match.
        case dive
    }

    var way = Way.deeper
}

/// Words come and go with the camera. Going deeper, the old ones pass by it. Going back, they
/// return from beside it. Nothing ever gets smaller than the screen, or the shade behind the
/// words would end before its edge.
private struct PassageTransition: Transition {
    let passage: Passage

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(PassageEffect(size: size(in: phase), isShown: phase.isIdentity))
    }

    /// Read at the moment it's needed: a view that leaves was drawn before the way was known.
    private func size(in phase: TransitionPhase) -> Double {
        switch (phase, passage.way) {
        case (.willAppear, .back): 1.05
        case (.didDisappear, .deeper): 1.06
        case (.didDisappear, .dive): 1.14
        default: 1
        }
    }
}

private struct PassageEffect: ViewModifier {
    let size: Double
    let isShown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            // Towards the soldier, who is where the camera is looking.
            .scaleEffect(reduceMotion ? 1 : size, anchor: UnitPoint(x: 0.5, y: 0.4))
            .opacity(isShown ? 1 : 0)
    }
}

extension AnyTransition {
    static func passage(_ passage: Passage) -> AnyTransition {
        let transition = AnyTransition(PassageTransition(passage: passage))
        return .asymmetric(
            insertion: transition.animation(.arriving(MenuBeat.screenComes).delay(MenuBeat.screenDelay)),
            removal: transition.animation(.easeIn(duration: MenuBeat.screenLeaves)))
    }
}

extension Animation {
    /// Fast at first, then slowing down hard.
    static func arriving(_ seconds: Double) -> Animation {
        .timingCurve(0.05, 0.7, 0.1, 1, duration: seconds)
    }
}

// MARK: - Roar

/// Trembles and takes a little fire once, when someone on the stage roars.
private struct Trembling: ViewModifier {
    let roar: Date?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        Performed(start: reduceMotion ? nil : roar, length: MenuBeat.trembleHeat.end) { time in
            let strength = time.map(MenuBeat.tremble.callAsFunction) ?? 0
            let time = time ?? 0
            content
                .offset(x: 2.4 * strength * sin(time * 131), y: 1.4 * strength * sin(time * 97 + 1))
                .shadow(color: Theme.ember.opacity(MenuBeat.trembleHeat(time)), radius: 9)
        }
    }
}

extension View {
    func trembles(with roar: Date?) -> some View { modifier(Trembling(roar: roar)) }
}

// MARK: - Seals

/// The ring that closes on a chosen seal, turns, and locks.
struct LockRing: View {
    let size: CGFloat
    let isLocked: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?

    var body: some View {
        Performed(start: start, length: MenuBeat.lockHeat.end) { time in
            let heat = time.map(MenuBeat.lockHeat.callAsFunction) ?? 0
            LockShape()
                .stroke(Theme.bone.mix(with: .white, by: heat), style: StrokeStyle(lineWidth: 1 + heat, lineCap: .butt))
                .shadow(color: Theme.corona.opacity(heat), radius: 6)
                .frame(width: size * 1.2, height: size * 1.2)
                .rotationEffect(.degrees(time.map(MenuBeat.lockTurn.callAsFunction) ?? 0))
                .scaleEffect(time.map(MenuBeat.lockSize.callAsFunction) ?? 1)
                .opacity(time.map(MenuBeat.lockShown.callAsFunction) ?? 1)
        }
        .opacity(isLocked ? 1 : 0)
        .animation(isLocked ? nil : .easeOut(duration: 0.18), value: isLocked)
        .onChange(of: isLocked) {
            if isLocked, !reduceMotion { start = .now }
        }
        .allowsHitTesting(false)
    }
}

/// A circle with four teeth that reach inwards.
private nonisolated struct LockShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            let radius = min(rect.width, rect.height) / 2
            path.addEllipse(in: rect)
            for tooth in 0..<4 {
                let angle = (Double(tooth) + 0.5) * .pi / 2
                for side in [-0.045, 0.045] {
                    path.move(to: CGPoint(x: rect.midX + cos(angle + side) * radius, y: rect.midY + sin(angle + side) * radius))
                    path.addLine(to: CGPoint(
                        x: rect.midX + cos(angle + side) * radius * 0.89, y: rect.midY + sin(angle + side) * radius * 0.89))
                }
            }
        }
    }
}

/// Struck into its place from above, with a flash and sparks.
private struct Stamped: ViewModifier {
    let start: Date?
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        Performed(start: reduceMotion ? nil : start, length: MenuBeat.stampHit + Sparks.life) { time in
            content
                .overlay {
                    if let time {
                        // Added to what is there, so the sign shows through.
                        Circle()
                            .fill(RadialGradient(
                                colors: [Theme.corona.opacity(0.65), Theme.ember.opacity(0.35)],
                                center: .center, startRadius: 0, endRadius: size / 2))
                            .opacity(MenuBeat.stampFlash(time))
                            .blendMode(.plusLighter)
                        Circle()
                            .stroke(Theme.corona, lineWidth: 1.5)
                            .scaleEffect(MenuBeat.stampShock(time))
                            .opacity(MenuBeat.stampFlash(time))
                    }
                }
                .scaleEffect(time.map(MenuBeat.stampSize.callAsFunction) ?? 1)
                .opacity(time.map(MenuBeat.stampShown.callAsFunction) ?? 1)
                .background {
                    if let time {
                        Sparks(
                            time: time - MenuBeat.stampHit, count: 14, color: Theme.corona, angles: 0...360,
                            reach: size * 1.1)
                    }
                }
        }
    }
}

extension View {
    func stamped(at start: Date?, size: CGFloat) -> some View { modifier(Stamped(start: start, size: size)) }
}

// MARK: - Touch

/// Where the screen was last touched, in the window. Buttons take light there.
enum LastTouch {
    fileprivate(set) static var place: CGPoint?
}

/// Sees every touch and takes none. Put it once behind everything.
struct TouchWatcher: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = WatcherView()
        // The window does the watching. This view fills the screen in front of the board, and
        // would swallow every touch meant for it.
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}

    private final class WatcherView: UIView, UIGestureRecognizerDelegate {
        private let recognizer = UITapGestureRecognizer(target: nil, action: nil)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            recognizer.delegate = self
            recognizer.cancelsTouchesInView = false
            window?.addGestureRecognizer(recognizer)
        }

        /// Asked before anything else hears of a touch. The answer is always no.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            LastTouch.place = touch.location(in: nil)
            return false
        }
    }
}

/// Light that wells up under the finger and spreads out when it lets go. Lay it over a button.
struct TouchLight: View {
    let isPressed: Bool
    let color: Color
    let radius: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame = CGRect.zero
    @State private var center = UnitPoint.center

    var body: some View {
        RadialGradient(
            stops: [
                .init(color: color, location: 0), .init(color: color.opacity(0.45), location: 0.4),
                .init(color: color.opacity(0), location: 1)
            ],
            center: center, startRadius: 0, endRadius: radius)
            .opacity(isPressed ? 1 : 0)
            .animation(.easeOut(duration: isPressed ? 0.08 : 0.4), value: isPressed)
            .blendMode(.plusLighter)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .onChange(of: isPressed) {
                guard isPressed else { return }
                // A key or VoiceOver can press it too, from no place at all.
                guard let place = LastTouch.place, frame.insetBy(dx: -40, dy: -40).contains(place), frame.width > 0 else {
                    return center = .center
                }
                center = UnitPoint(x: (place.x - frame.minX) / frame.width, y: (place.y - frame.minY) / frame.height)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
