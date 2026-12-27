import Foundation

/// Sorts everything on the field into as few draw calls as possible, and leaves out what
/// can't be seen.
nonisolated struct DrawList: Sendable {
    /// Neighboring instances that share a model and a level of detail.
    struct Batch: Equatable, Sendable {
        let model: UnitModel
        let level: Int
        let first: Int
        let count: Int
    }

    private struct Key: Hashable {
        let model: UnitModel
        let level: Int
    }

    /// Instances by model and level, in the order in which each came up first.
    private struct Groups {
        private(set) var keys: [Key] = []
        private(set) var units: [Key: [UnitInstance]] = [:]

        mutating func add(_ instance: UnitInstance, _ key: Key) {
            if units[key] == nil { keys.append(key) }
            units[key, default: []].append(instance)
        }
    }

    /// Batches start at a multiple of this. Buffers can only be bound at certain offsets.
    static let alignment = 4

    private(set) var instances: [UnitInstance] = []
    /// Roughly from near to far, so that near ones hide what is behind them.
    private(set) var whole: [Batch] = []
    /// Appearing or vanishing. They let the ground show through, which costs more.
    private(set) var fading: [Batch] = []
    /// Pieces of the ground, which are drawn like the ground.
    private(set) var slabs: [Batch] = []
    /// Mirror images in still water. They are turned inside out.
    private(set) var mirrored: [Batch] = []
    private(set) var spectres: [Batch] = []
    private(set) var wholeShadows: [Batch] = []
    private(set) var fadingShadows: [Batch] = []

    /// What has to be known about a model.
    struct Shape {
        let extent: UnitFile.Extent
        let levels: [UnitFile.Level]
    }

    /// `steadySight` is the same view without swaying. It chooses the detail, which would
    /// otherwise flicker. `shape` is nil for a model there is no file for.
    init(
        _ units: [PlacedUnit], sight: Sight, steadySight: Sight, shadow: ShadowView, renderHeight: Double,
        shape: (UnitModel) -> Shape?
    ) {
        var whole = Groups()
        var fading = Groups()
        var slabs = Groups()
        var mirrored = Groups()
        var spectres = Groups()
        var wholeShadows = Groups()
        var fadingShadows = Groups()

        var shapes: [UnitModel: Shape] = [:]
        for model in Set(units.map(\.model)) { shapes[model] = shape(model) }

        var visible: [(key: Key, instance: UnitInstance, depth: Double)] = []
        for unit in units {
            guard let shape = shapes[unit.model], !shape.levels.isEmpty, unit.instance.state.w > 0 else { continue }
            let instance = unit.instance
            // Below 0 for a mirror image.
            let scale = Double(abs(instance.pose.w))
            let middle = SIMD3(
                Double(instance.place.x), Double(instance.place.y) + shape.extent.middle * Double(instance.pose.w), Double(instance.place.z))
            let radius = shape.extent.radius * scale
            let depth = sight.depth(of: middle)
            let away = max(0.1, steadySight.depth(of: middle))
            let height = shape.extent.height * scale / (away * 2 * sight.lens) * renderHeight
            let level = UnitFile.level(of: shape.levels, height: height)

            if sight.sees(middle, radius: radius) {
                visible.append((Key(model: unit.model, level: level), instance, depth))
            }
            if unit.castsShadow, shadow.sees(middle, radius: radius) {
                // Shadows are soft, so they get by with less detail.
                let key = Key(model: unit.model, level: min(level + 1, shape.levels.count - 1))
                if instance.state.w >= 1 { wholeShadows.add(instance, key) } else { fadingShadows.add(instance, key) }
            }
        }
        visible.sort { $0.depth < $1.depth }
        for (key, instance, _) in visible {
            if case .slab = key.model {
                slabs.add(instance, key)
            } else if instance.pose.w < 0 {
                mirrored.add(instance, key)
            } else if instance.state.w >= 1 {
                whole.add(instance, key)
            } else {
                fading.add(instance, key)
            }
        }
        for (key, instance, _) in visible.reversed() where key.model.isFighter && instance.state.y > 0 {
            spectres.add(instance, key)
        }
        self.whole = add(whole)
        self.fading = add(fading)
        self.slabs = add(slabs)
        self.mirrored = add(mirrored)
        self.spectres = add(spectres)
        self.wholeShadows = add(wholeShadows)
        self.fadingShadows = add(fadingShadows)
    }

    private mutating func add(_ groups: Groups) -> [Batch] {
        groups.keys.compactMap { key in
            guard let group = groups.units[key] else { return nil }
            while !instances.count.isMultiple(of: Self.alignment) { instances.append(UnitInstance()) }
            let batch = Batch(model: key.model, level: key.level, first: instances.count, count: group.count)
            instances += group
            return batch
        }
    }
}
