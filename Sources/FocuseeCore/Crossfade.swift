import Foundation

/// Opacity for the two stacked overlays on one display.
///
/// When focus moves, the overlay in place stays put and fades out (`back`) while the other one fades in
/// beneath the new window (`front`). Windows behind both see the combined darkness, which is kept steady,
/// so the background never flashes brighter during a switch.
public struct Crossfade: Equatable, Sendable {
    public private(set) var front = 0.0
    public private(set) var back = 0.0
    public private(set) var target = 0.0
    private var startFront = 0.0
    private var startTotal = 0.0

    public init() {}

    public var total: Double { 1 - (1 - front) * (1 - back) }

    /// Focus moved: the current darkness becomes the back overlay and a clear front one takes over.
    public mutating func swap() {
        back = total
        front = 0
    }

    public mutating func begin(target: Double) {
        self.target = target
        startFront = front
        startTotal = total
    }

    public mutating func update(progress: Double) {
        let t = min(max(progress, 0), 1)
        guard t < 1 else { front = target; back = 0; return }
        let eased = t * t * (3 - 2 * t)
        let total = startTotal + (target - startTotal) * eased
        front = startFront + (target - startFront) * eased
        back = front >= 1 ? 0 : min(max(1 - (1 - total) / (1 - front), 0), 1)
    }
}
