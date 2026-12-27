import SwiftUI

/// The road of a night over the abyss. The stage draws it once it can. Until then the same
/// islands are drawn here.
struct RoadMap: View {
    let run: NightRun
    let roads: [Road]
    @Binding var selection: Int
    let isWide: Bool
    /// Where the stage shows an island, or nil if it shows none.
    let place: (Int) -> CGPoint?

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            let chain = RoadChain(size: proxy.size, isWide: isWide, step: run.step)
            ZStack {
                if place(selection) == nil {
                    RoadDrawing(chain: chain, run: run, roads: roads, selection: selection, isBold: contrast == .increased)
                        .transition(.opacity)
                }
                ForEach(roads.indices, id: \.self) { index in
                    island(index, at: place(index) ?? chain.open(index, of: roads.count).center, square: chain.square)
                }
            }
        }
        .ignoresSafeArea()
    }

    private func island(_ index: Int, at center: CGPoint, square: Double) -> some View {
        let road = roads[index]
        return Button {
            guard selection != index else { return }
            selection = index
            Feedback.shared.play(.tap)
        } label: {
            Color.clear
                .frame(width: max(44, square * 7.6), height: max(44, square * 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(Text(road.field.title)), \(Text(road.encounter.title))"))
        .accessibilityValue(Text("\(Text(road.terms)). \(Text(road.promise))"))
        .accessibilityHint("Chooses this road")
        .accessibilityAddTraits(selection == index ? .isSelected : [])
        .position(center)
    }
}

/// The road as a drawing: mist, islands, and stones that lead from one to the next.
private struct RoadDrawing: View {
    let chain: RoadChain
    let run: NightRun
    let roads: [Road]
    let selection: Int
    let isBold: Bool

    var body: some View {
        ZStack {
            AbyssBackdrop()
            Canvas { context, _ in
                drawFire(in: context)
                for distance in chain.later { drawLater(distance, in: context) }
                drawRoads(in: context)
                drawHere(in: context)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawFire(in context: GraphicsContext) {
        let fire = chain.fire
        glow(at: fire, size: CGSize(width: 150, height: 46), color: Color(red: 0.345, green: 0.235, blue: 0.188), light: 0.5, in: context)
        glow(at: fire, size: CGSize(width: 30, height: 16), color: Theme.ember, light: 0.9, in: context)
        glow(at: fire, size: CGSize(width: 7, height: 5), color: Theme.corona, light: 1, in: context)
    }

    private func drawLater(_ distance: Int, in context: GraphicsContext) {
        let spot = chain.ahead(distance)
        let step = run.step + distance
        let isLord = step % 3 == 2
        let before = distance > 1 ? chain.ahead(distance - 1) : nil
        let start = before.map { CGPoint(x: $0.center.x, y: $0.center.y - $0.square * 1.8) }
            ?? CGPoint(x: chain.here.center.x, y: chain.open(0, of: 1).center.y - chain.square * 1.3)
        drawStones(
            from: start, to: CGPoint(x: spot.center.x, y: spot.center.y + spot.square * 1.5), count: 7,
            widths: ((before?.square ?? chain.square) * 0.25, spot.square * 0.35), color: Theme.bronze.opacity(0.3), in: context)
        FieldDrawing(
            field: Field.named(field(at: step)), center: spot.center, square: spot.square, far: spot.far, light: 0.25
        ).draw(in: context)
        if isLord {
            let radius = spot.square + 3
            let circle = Path(ellipseIn: CGRect(
                x: spot.center.x - radius, y: spot.center.y - spot.square * 2 - 2 * radius, width: 2 * radius, height: 2 * radius))
            let isNext = step / 3 == run.watch
            var lit = context
            if isNext { lit.addFilter(.shadow(color: Theme.ember, radius: 5)) }
            context.fill(circle, with: .color(Theme.void))
            lit.stroke(circle, with: .color(isNext ? Theme.ember : Theme.bronze.opacity(0.5)), lineWidth: 1.4)
        }
        glow(
            at: CGPoint(x: spot.center.x, y: spot.center.y + spot.square * 2),
            size: CGSize(width: spot.square * 8, height: spot.square * 2.4), color: Self.mist, light: 0.5, in: context)
    }

    private func drawRoads(in context: GraphicsContext) {
        let spots = roads.indices.map { chain.open($0, of: roads.count) }
        glow(
            at: CGPoint(x: chain.here.center.x, y: spots[0].center.y + chain.square * 3.4),
            size: CGSize(width: chain.square * 11, height: chain.square * 2.8), color: Self.mist, light: 0.55, in: context)
        for (index, spot) in spots.enumerated() {
            let isChosen = index == selection
            drawStones(
                from: CGPoint(x: chain.here.center.x, y: chain.here.center.y - chain.square * 1.6),
                to: CGPoint(x: spot.center.x + (chain.here.center.x - spot.center.x) * 0.1, y: spot.center.y + chain.square * 2.1),
                count: 8, widths: (chain.square * 0.38, chain.square * 0.28),
                color: Theme.corona.opacity(isChosen ? 0.85 : 0.2), in: context)
            FieldDrawing(
                field: Field.named(roads[index].field), center: spot.center, square: spot.square * (isChosen ? 1.04 : 0.95),
                far: isChosen ? 0 : 0.22, light: isChosen ? 0.95 : 0.45, isChosen: isChosen, isBold: isBold
            ).draw(in: context)
            glow(
                at: CGPoint(x: spot.center.x, y: spot.center.y + chain.square * 4.8),
                size: CGSize(width: chain.square * 4.8, height: chain.square * 1.4), color: Self.mist, light: 0.45, in: context)
        }
    }

    /// The island the player stands on, with a light above the Vigil's ring.
    private func drawHere(in context: GraphicsContext) {
        let here = chain.here
        FieldDrawing(
            field: Field.named(run.history.last?.field ?? .hill), center: here.center, square: here.square, far: here.far, light: 0.35
        ).draw(in: context)
        let (x, top) = (here.center.x, here.center.y - here.square * 5.4)
        let foot = here.center.y - here.square * 1.4
        var beam = Path()
        beam.addLines([
            CGPoint(x: x - 1, y: top), CGPoint(x: x + 1, y: top), CGPoint(x: x + here.square * 0.42, y: foot),
            CGPoint(x: x - here.square * 0.42, y: foot)
        ])
        context.fill(beam, with: .linearGradient(
            Gradient(colors: [Theme.corona.opacity(0), Theme.corona.opacity(0.3)]),
            startPoint: CGPoint(x: x, y: top), endPoint: CGPoint(x: x, y: foot)))
        var ring = context
        ring.addFilter(.shadow(color: Theme.corona.opacity(0.8), radius: 6))
        ring.stroke(
            Path { path in
                path.addArc(
                    center: CGPoint(x: x, y: foot - here.square * 0.75), radius: here.square * 0.4,
                    startAngle: .degrees(-62), endAngle: .degrees(242), clockwise: false)
            },
            with: .color(Theme.corona), lineWidth: 2.4)
    }

    /// Broken slabs that lead from one island to the next.
    private func drawStones(
        from start: CGPoint, to end: CGPoint, count: Int, widths: (Double, Double), color: Color, in context: GraphicsContext
    ) {
        for index in 1..<count {
            let share = Double(index) / Double(count)
            let x = start.x + (end.x - start.x) * share
            let y = start.y + (end.y - start.y) * share + sin(share * .pi) * 6
            let width = (widths.0 + (widths.1 - widths.0) * share) * (0.8 + 0.4 * abs(sin(Double(index) * 4.7)))
            var stone = Path()
            stone.addLines([
                CGPoint(x: x - width, y: y), CGPoint(x: x - width * 0.7, y: y - width * 0.45),
                CGPoint(x: x + width * 0.9, y: y - width * 0.4), CGPoint(x: x + width, y: y + width * 0.1)
            ])
            stone.closeSubpath()
            context.fill(stone, with: .color(color))
        }
    }

    private static let mist = Color(red: 0.157, green: 0.184, blue: 0.227)

    private func glow(at center: CGPoint, size: CGSize, color: Color, light: Double, in context: GraphicsContext) {
        guard size.width > 0 else { return }
        var flat = context
        flat.translateBy(x: center.x, y: center.y)
        flat.scaleBy(x: 1, y: size.height / size.width)
        flat.fill(
            Path(ellipseIn: CGRect(x: -size.width, y: -size.width, width: 2 * size.width, height: 2 * size.width)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: color.opacity(light), location: 0), .init(color: color.opacity(light * 0.45), location: 0.5),
                    .init(color: color.opacity(0), location: 1)
                ]),
                center: .zero, startRadius: 0, endRadius: size.width))
    }

    /// Lords are known from the start. What the roads before them lead to isn't, so any shape will do.
    private func field(at step: Int) -> Field.Place {
        if step % 3 == 2, let lord = Trial.all.first(where: { $0.id == run.lords[step / 3] }) { return lord.field }
        let shapes: [Field.Place] = [.span, .crown, .pyre, .lake, .causeway, .nave]
        return shapes[(step * 5 + 1) % shapes.count]
    }
}

/// Night above, a band of mist at the horizon, and nothing below.
struct AbyssBackdrop: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void, location: 0),
                .init(color: Color(red: 0.055, green: 0.07, blue: 0.09), location: 0.14),
                .init(color: Color(red: 0.169, green: 0.196, blue: 0.239), location: 0.235),
                .init(color: Color(red: 0.149, green: 0.173, blue: 0.208), location: 0.3),
                .init(color: Color(red: 0.07, green: 0.086, blue: 0.106), location: 0.62),
                .init(color: Theme.void, location: 1)
            ],
            startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}
