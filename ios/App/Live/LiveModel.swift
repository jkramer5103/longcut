// What guidance needs of live/LiveModel.kt; stage 7 adds the sources behind `LiveFeed`.
import Foundation

enum LiveKind: Sendable { case jam, works, closure, accident, hazard }

struct LiveEvent: Equatable, Sendable {
    var id: String
    var kind: LiveKind
    var line: [LatLon]
    var delayS: Int? = nil
    var closed = false
}

struct BBox: Equatable, Sendable {
    var south: Double
    var west: Double
    var north: Double
    var east: Double
}

/// `LiveRepository` as guidance and planning see it; none until stage 7.
@MainActor protocol LiveFeed: AnyObject {
    var events: [LiveEvent] { get }
    /// Motorways along the way, such as `A7`: some sources are asked per road.
    var motorways: [String] { get set }
    func refresh(_ box: BBox) async
}
