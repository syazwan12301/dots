import SwiftUI

/// The look of the interface: bone and bronze on black stone, lit by the two forces.
enum Theme {
    static let void = Color(red: 0.027, green: 0.031, blue: 0.039)
    static let basalt = Color(red: 0.082, green: 0.090, blue: 0.106)
    static let slate = Color(red: 0.165, green: 0.180, blue: 0.208)
    // Colors kept as assets are brighter with Increase Contrast.
    static let ash = Color("Ash")
    /// Text.
    static let bone = Color(red: 0.914, green: 0.894, blue: 0.855)
    /// Lines, and things you can touch.
    static let bronze = Color("Bronze")
    /// The Vigil's light.
    static let corona = Color(red: 1, green: 0.914, blue: 0.769)
    /// The Brood's light.
    static let ember = Color("Ember")
    static let deepEmber = Color(red: 0.557, green: 0.106, blue: 0.039)

    static func color(for player: Player) -> Color {
        player == .black ? corona : ember
    }
}

extension Font {
    /// The inscription face, for names, titles and big numbers.
    static func display(
        _ size: CGFloat, relativeTo style: TextStyle = .title, weight: Weight = .regular
    ) -> Font {
        let isBold = [Weight.semibold, .bold, .heavy, .black].contains(weight)
        return .custom(isBold ? "Optima-Bold" : inscription, size: size, relativeTo: style)
    }

    /// The inscription face at one exact size, for figures that can't grow.
    static func engraved(_ size: CGFloat) -> Font {
        .custom(inscription, fixedSize: size)
    }

    /// The Bold Text setting only reaches the system's own fonts by itself.
    private static var inscription: String {
        UIAccessibility.isBoldTextEnabled ? "Optima-Bold" : "Optima-Regular"
    }

    /// Everything small or functional.
    static func ui(_ style: TextStyle, weight: Weight = .regular) -> Font {
        .system(style, design: .default, weight: weight)
    }
}

/// A bar of worked bronze with dark type, for the one main action on a screen.
struct BronzeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BronzeBar(configuration: configuration)
    }

    private struct BronzeBar: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var glint: Date?

        var body: some View {
            let shape = CutPlate()
            configuration.label
                .font(.display(21, relativeTo: .title3, weight: .bold))
                .foregroundStyle(Theme.void)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56)
                .shadow(color: Theme.corona.opacity(0.35), radius: 0, y: 1)
                .background {
                    // Lights the metal and leaves the letters dark.
                    ZStack {
                        shape.fill(LinearGradient(
                            stops: [
                                .init(color: Color(red: 0.640, green: 0.494, blue: 0.316), location: 0),
                                .init(color: Color(red: 0.722, green: 0.573, blue: 0.380), location: 0.3),
                                .init(color: Theme.bronze, location: 0.55),
                                .init(color: Color(red: 0.640, green: 0.494, blue: 0.316), location: 1)
                            ],
                            startPoint: .leading, endPoint: .trailing))
                        shape.fill(LinearGradient(
                            colors: [Theme.corona.opacity(0.2), .clear, Theme.void.opacity(0.06)],
                            startPoint: .top, endPoint: .bottom))
                        // A cut line just inside the edge.
                        Rectangle()
                            .stroke(Theme.void.opacity(0.35), lineWidth: 1)
                            .padding(4.5)
                        Glint(start: glint)
                            .clipShape(shape)
                        TouchLight(isPressed: configuration.isPressed, color: Theme.corona.opacity(0.4), radius: 150)
                            .clipShape(shape)
                    }
                }
                .overlay {
                    // Light catches the upper edge, as it does on the stones.
                    shape.stroke(
                        LinearGradient(
                            colors: [Theme.corona.opacity(0.8), Theme.corona.opacity(0.08)],
                            startPoint: .top, endPoint: .bottom),
                        lineWidth: 1)
                }
                .modifier(Struck(isPressed: configuration.isPressed))
                .saturation(isEnabled ? 1 : 0)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(.rect)
                .animation(.easeOut(duration: 0.25), value: isEnabled)
                .task(id: isEnabled && !reduceMotion) {
                    guard isEnabled, !reduceMotion else { return }
                    while (try? await Task.sleep(for: .seconds(MenuBeat.glintPause))) != nil { glint = .now }
                }
        }
    }
}

/// A slow light that crosses the main button now and then.
private struct Glint: View {
    let start: Date?

    var body: some View {
        Performed(start: start, length: MenuBeat.glint.end) { time in
            if let time {
                let place = MenuBeat.glint(time)
                LinearGradient(
                    stops: [
                        .init(color: Theme.corona.opacity(0), location: 0),
                        .init(color: Theme.corona.opacity(0.36 * MenuBeat.glintLight(time)), location: 0.5),
                        .init(color: Theme.corona.opacity(0), location: 1)
                    ],
                    startPoint: UnitPoint(x: place - 0.16, y: 0.2), endPoint: UnitPoint(x: place + 0.16, y: 0.8))
                    .blendMode(.plusLighter)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Gives under the finger, and rings like struck metal when it's let go.
struct Struck: ViewModifier {
    let isPressed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var release: Date?

    func body(content: Content) -> some View {
        Performed(start: release, length: MenuBeat.releaseLight.end) { time in
            content
                .brightness(0.1 * (time.map(MenuBeat.releaseLight.callAsFunction) ?? 0))
                .scaleEffect(time.map(MenuBeat.releaseSize.callAsFunction) ?? 1)
        }
        .scaleEffect(isPressed && !reduceMotion ? MenuBeat.pressedSize : 1)
        // The release takes over at once from where the press left it.
        .animation(isPressed ? .easeOut(duration: 0.08) : nil, value: isPressed)
        .onChange(of: isPressed) { release = isPressed || reduceMotion ? nil : .now }
    }
}

/// Text over a hairline, for everything that isn't the main action.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietLabel(configuration: configuration)
    }

    private struct QuietLabel: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorSchemeContrast) private var contrast

        var body: some View {
            configuration.label
                .font(.display(18, relativeTo: .body))
                .foregroundStyle(configuration.isPressed ? Theme.corona : Theme.bone)
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Theme.bronze.opacity(configuration.isPressed || contrast == .increased ? 1 : 0.75))
                        .frame(height: contrast == .increased ? 2 : 1)
                }
                .background { TouchLight(isPressed: configuration.isPressed, color: Theme.bronze.opacity(0.45), radius: 90) }
                .modifier(Struck(isPressed: configuration.isPressed))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(.rect)
                .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
        }
    }
}

/// A plain glyph with a 48 point target.
struct IconButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    @Environment(\.interfaceScale) private var scale

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 19 * max(1, scale), weight: .regular))
                .frame(width: 48, height: 48)
                .contentShape(.rect)
        }
        .buttonStyle(GlyphButtonStyle())
        .accessibilityLabel(Text(title))
        .accessibilityShowsLargeContentViewer { Label(title, systemImage: systemImage) }
    }

    private struct GlyphButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(configuration.isPressed ? Theme.corona : Theme.bone.opacity(0.85))
                .shadow(color: Theme.void.opacity(0.8), radius: 6)
                .background { TouchLight(isPressed: configuration.isPressed, color: Theme.bronze.opacity(0.5), radius: 30) }
                .opacity(isEnabled ? 1 : 0.4)
                .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
        }
    }
}

/// An inlaid bronze line that fades out at both ends. It draws itself from the middle.
struct Hairline: View {
    /// How long it waits before it draws itself.
    var delay = 0.0

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDrawn = false

    var body: some View {
        let strength = contrast == .increased ? 1 : 0.65
        LinearGradient(
            stops: [
                .init(color: Theme.bronze.opacity(0), location: 0),
                .init(color: Theme.bronze.opacity(strength), location: 0.18),
                .init(color: Theme.bronze.opacity(strength), location: 0.82),
                .init(color: Theme.bronze.opacity(0), location: 1)
            ],
            startPoint: .leading, endPoint: .trailing)
            .frame(height: contrast == .increased ? 2 : 1)
            .scaleEffect(x: isDrawn || reduceMotion ? 1 : 0)
            .onAppear {
                withAnimation(.arriving(0.6).delay(delay)) { isDrawn = true }
            }
            .accessibilityHidden(true)
    }
}

/// A plate with its corners cut off.
struct CutPlate: Shape {
    var cut: CGFloat = 5

    nonisolated func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
            path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
            path.closeSubpath()
        }
    }
}

extension View {
    /// Lets the scene fall into the dark behind text at the top or bottom of the screen.
    /// Use it on a view that fills the screen.
    func scrim(_ edge: VerticalEdge, height: CGFloat) -> some View {
        background { Scrim(edge: edge, height: height) }
    }
}

private struct Scrim: View {
    let edge: VerticalEdge
    let height: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 0) {
            if edge == .bottom { Spacer(minLength: 0) }
            LinearGradient(
                // Eased stops: a straight fade shows a visible edge where it ends.
                stops: [
                    .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.92), location: 0),
                    .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.78), location: 0.25),
                    .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.45), location: 0.55),
                    .init(color: Theme.void.opacity(0.14), location: 0.82),
                    .init(color: Theme.void.opacity(0), location: 1)
                ],
                startPoint: edge == .top ? .top : .bottom,
                endPoint: edge == .top ? .bottom : .top)
                // Never taller than the screen, where it would miss the edge it belongs to.
                .frame(maxHeight: height)
                .layoutPriority(1)
            if edge == .top { Spacer(minLength: 0) }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
