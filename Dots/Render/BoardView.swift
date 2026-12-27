import MetalKit
import SwiftUI

/// The board, or the title scene behind the menus, across the whole screen.
///
/// Touch a square to see the fighter there, slide to aim, and lift to send him. Two fingers
/// zoom. There is one for the whole app, at the back.
struct BoardView: View {
    let stage: BoardStage
    /// Whether something covers all of it.
    var isPaused = false

    /// Shows pictures instead of the live view. Snapshot tests set this, because Metal
    /// views come out black in a snapshot.
    static var showsStills = false

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiatesWithoutColor
    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashes

    var body: some View {
        if Self.showsStills { StillBoard(stage: stage) } else { live }
    }

    private var live: some View {
        BoardSurface(
            stage: stage, isRunning: !isPaused && scenePhase == .active,
            needs: BoardNeeds(
                reducesMotion: reduceMotion, holdsStill: isVoiceOverOn, increasesContrast: contrast == .increased,
                differentiatesWithoutColor: differentiatesWithoutColor, dimsFlashes: dimsFlashes))
    }
}

/// The stage at rest, drawn again a few times a second.
private struct StillBoard: View {
    let stage: BoardStage
    @State private var picture: CGImage?

    var body: some View {
        GeometryReader { proxy in
            Theme.void
                .overlay { if let picture { Image(decorative: picture, scale: 1).resizable() } }
                .task(id: proxy.size) {
                    while !Task.isCancelled {
                        stage.size = SIMD2(Double(proxy.size.width), Double(proxy.size.height))
                        stage.finishMovements()
                        picture = try? BoardRenderer.image(
                            of: stage, width: Int(proxy.size.width * 1.5), height: Int(proxy.size.height * 1.5))
                        try? await Task.sleep(for: .milliseconds(400))
                    }
                }
        }
    }
}

/// Accessibility settings that change how the board looks and moves.
private struct BoardNeeds: Equatable {
    let reducesMotion: Bool
    let holdsStill: Bool
    let increasesContrast: Bool
    let differentiatesWithoutColor: Bool
    let dimsFlashes: Bool
}

private struct BoardSurface: UIViewRepresentable {
    let stage: BoardStage
    let isRunning: Bool
    let needs: BoardNeeds

    func makeUIView(context: Context) -> BoardMetalView { BoardMetalView(stage: stage) }

    func updateUIView(_ view: BoardMetalView, context: Context) {
        stage.reducesMotion = needs.reducesMotion
        stage.holdsStill = needs.holdsStill
        stage.increasesContrast = needs.increasesContrast
        stage.differentiatesWithoutColor = needs.differentiatesWithoutColor
        stage.dimsFlashes = needs.dimsFlashes
        view.isRunning = isRunning
    }

    static func dismantleUIView(_ view: BoardMetalView, coordinator: ()) {
        view.isRunning = false
    }
}

private extension Utterance {
    /// What is heard. Nil for clips without a voice.
    var voice: Voice? {
        switch clip {
        case .roar: .roar
        case .die: .death
        case .flinch: .hurt
        case .wake: .wake
        case .fidget: .growl
        case .arrive, .cast: .effort
        // The giant's scenes have sounds of their own.
        default: nil
        }
    }
}

private extension BoardStage.Moment {
    var sound: Feedback.Sound {
        switch self {
        case .rim: .rim
        case .breakOut: .breakOut
        case .giantEyes: .giantEyes
        case .giantClimb: .giantClimb
        case .giantFall: .giantFall
        case .giantBreak: .giantBreak
        }
    }
}

/// Hosts the Metal layer, sets the pace, and turns fingers into moves of the stage.
final class BoardMetalView: MTKView, UIGestureRecognizerDelegate {
    private let stage: BoardStage
    private(set) var renderer: BoardRenderer?
    private lazy var access = BoardAccessibility(view: self)

    /// Whether to draw at all. The board stands still while the app is in the background.
    var isRunning = false {
        didSet { if isRunning != oldValue { updateLink() } }
    }

    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    private var lastPowerCheck: CFTimeInterval = 0
    private var lastBusy: CFTimeInterval = 0
    private var rate = 0
    private var cameraWasMoving = false
    /// False once a second finger has joined the first.
    private var pressCounts = false

    init(stage: BoardStage) {
        self.stage = stage
        let device = MTLCreateSystemDefaultDevice()
        super.init(frame: .zero, device: device)
        backgroundColor = UIColor(Theme.void)
        isOpaque = true
        // The display link below sets the pace.
        isPaused = true
        enableSetNeedsDisplay = false
        colorPixelFormat = BoardPipelines.screenFormat
        framebufferOnly = true
        isMultipleTouchEnabled = true
        // Said out loud, so that wide-gamut screens don't stretch the colors.
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        if let device { renderer = BoardRenderer(stage: stage, device: device) }
        delegate = renderer
        stage.onVoice = { utterance in
            guard let voice = utterance.voice else { return }
            Feedback.shared.voice(voice, of: utterance.model, pan: utterance.pan, distance: utterance.distance)
        }
        stage.onMoment = { Feedback.shared.play($0.sound) }
        addGestures()
        connectAccessibility()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("BoardMetalView is created in code")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        stage.size = SIMD2(Double(bounds.width), Double(bounds.height))
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateLink()
    }

    // MARK: - Pace

    private func updateLink() {
        guard isRunning, window != nil, renderer != nil else {
            link?.invalidate()
            link = nil
            return
        }
        guard link == nil else { return }
        let link = CADisplayLink(target: FrameTicker(view: self), selector: #selector(FrameTicker.tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        lastFrame = nil
        lastBusy = 0
        rate = 0
    }

    fileprivate func tick(_ link: CADisplayLink) {
        guard let renderer, renderer.isReady else { return }
        let now = link.targetTimestamp
        stage.advance(by: lastFrame.map { now - $0 } ?? 1 / 60)
        lastFrame = now
        if stage.isBusy || lastBusy == 0 { lastBusy = now }

        if now - lastPowerCheck > 1 {
            lastPowerCheck = now
            let process = ProcessInfo.processInfo
            let isHot = process.thermalState == .serious || process.thermalState == .critical
            renderer.setSavingPower(isHot || process.isLowPowerModeEnabled)
        }
        let display = window?.screen.maximumFramesPerSecond ?? 60
        renderer.adapt(frameRate: rate, display: display)
        let wanted = renderer.frameRate(quietTime: now - lastBusy, display: display)
        if wanted != rate {
            rate = wanted
            renderer.frameRateChanged()
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: Float(wanted > 60 ? 80 : 30), maximum: Float(wanted), preferred: Float(wanted))
        }

        if cameraWasMoving, !stage.camera.isMoving { access.cameraDidSettle() }
        cameraWasMoving = stage.camera.isMoving
        draw()
    }

    // MARK: - Gestures

    private func addGestures() {
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handlePress))
        press.minimumPressDuration = 0
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
        // One finger aims, and never moves the field.
        pan.minimumNumberOfTouches = 2
        pan.allowedScrollTypesMask = .all
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch))
        for gesture in [press, pan, pinch] {
            gesture.delegate = self
            addGestureRecognizer(gesture)
        }
    }

    /// All three work together. A second finger cancels the press.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        otherGestureRecognizer.view === self
    }

    private func spot(of gesture: UIGestureRecognizer) -> SIMD2<Double> {
        let place = gesture.location(in: self)
        return SIMD2(Double(place.x), Double(place.y))
    }

    private func cancelPress() {
        pressCounts = false
        stage.pressEnded()
    }

    /// Touching shows the fighter, sliding moves him, and lifting sends him.
    @objc private func handlePress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            pressCounts = true
            stage.pressBegan(at: spot(of: gesture))
        case .changed where pressCounts:
            if gesture.numberOfTouches > 1 { cancelPress() } else { stage.pressMoved(to: spot(of: gesture)) }
        case .ended where pressCounts:
            pressCounts = false
            stage.tap(at: spot(of: gesture))
        case .cancelled, .failed:
            cancelPress()
        default:
            break
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            if gesture.state == .began { cancelPress() }
            let move = gesture.translation(in: self)
            gesture.setTranslation(.zero, in: self)
            stage.pinch(by: 1, about: spot(of: gesture), moved: SIMD2(Double(move.x), Double(move.y)))
        case .ended, .cancelled, .failed:
            stage.pinchEnded()
            access.cameraDidSettle()
        default:
            break
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            if gesture.state == .began { cancelPress() }
            stage.pinch(by: Double(gesture.scale), about: spot(of: gesture))
            gesture.scale = 1
        case .ended, .cancelled, .failed:
            stage.pinchEnded()
            access.cameraDidSettle()
        default:
            break
        }
    }

    // MARK: - Accessibility

    private func connectAccessibility() {
        let stage = stage
        access.locate = { stage.restingPoint(of: $0) }
        access.pick = { stage.restingSquare(at: $0) }
        access.reveal = { stage.show($0) }
        access.tap = { stage.choose($0) }
        access.useSkill = { stage.onSkill?($0, $1) }
        let update = { [weak self] in
            guard let self else { return }
            access.isActive = !stage.isHero && !stage.isCovered
            access.show(BoardSpeech(
                board: stage.board, names: stage.names, acceptsMoves: stage.acceptsMoves,
                selectedSkill: stage.selectedSkill))
        }
        stage.onChange = update
        update()
    }

    override var accessibilityElements: [Any]? {
        get { access.elements }
        set {}
    }

    override var accessibilityCustomRotors: [UIAccessibilityCustomRotor]? {
        get { access.rotors }
        set {}
    }

    override var accessibilityContainerType: UIAccessibilityContainerType {
        get { .semanticGroup }
        set {}
    }

    override var accessibilityLabel: String? {
        get { String(localized: "Board") }
        set {}
    }
}

/// Stands between the display link, which keeps its target alive, and the view.
private final class FrameTicker: NSObject {
    private weak var view: BoardMetalView?

    init(view: BoardMetalView) {
        self.view = view
    }

    @objc func tick(_ link: CADisplayLink) {
        if let view { view.tick(link) } else { link.invalidate() }
    }
}
