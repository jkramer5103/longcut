// The shapes of core/src/api.rs, as far as the iPhone app reads or sends them.
// Keys are snake_case on the wire; the coders in Core.swift convert them.
import Foundation

typealias LatLon = [Double]

enum Profile: String, Codable, CaseIterable, Sendable { case foot, bike, scooter, car }
enum Kind: String, Codable, Sendable { case scenic, balanced, direct, round }

struct Meta: Codable, Sendable, Equatable {
    let id: String
    let name: String
    /// South, west, north, east.
    let bbox: [Double]
    var osmDate: String?

    func covers(_ at: LatLon) -> Bool {
        (bbox[0]...bbox[2]).contains(at[0]) && (bbox[1]...bbox[3]).contains(at[1])
    }
}

struct RouteReq: Encodable, Sendable {
    let from: LatLon
    let to: LatLon
    let profile: Profile
    let time: Int
    var only: Kind?
}

struct RoundReq: Encodable, Sendable {
    let from: LatLon
    let profile: Profile
    let time: Int
    let durS: Double
    let seed: Int
}

struct SearchReq: Encodable, Sendable {
    let q: String
    var near: LatLon?
    var limit = 12
}

struct Hit: Codable, Sendable, Equatable {
    var id: String?
    let name: String
    var area: String
    let kind: String
    let at: LatLon
    var distM: Double?
}

struct Routes: Codable, Sendable { let routes: [Route] }

// `nav_start` sends a route back to the core, so every field it needs is kept.
struct Route: Codable, Sendable, Equatable {
    let kind: Kind
    let durS: Double
    let lenM: Double
    let upM: Double
    let downM: Double
    let beauty: Double
    let line: [LatLon]
    let segs: [Seg]
    let why: [Why]
    let pois: [RoutePoi]
    let steps: [Step]
    let warn: [String]
}

struct Seg: Codable, Sendable, Equatable {
    let i: Int
    let beauty: Int
    let lenM: Double
    let durS: Double
    let push: Bool
    let steps: Bool
    let f: [Int]
}

struct Why: Codable, Sendable, Equatable {
    let k: String
    let m: Double
}

struct RoutePoi: Codable, Sendable, Equatable {
    let at: LatLon
    let m: Double
    let offM: Double
    let kind: String
    let name: String
    let rank: Int
}

enum Turn: String, Codable, Sendable {
    case depart, straight, left, right, roundabout, push, ride, ferry, arrive
    case slightLeft = "slight_left", sharpLeft = "sharp_left"
    case slightRight = "slight_right", sharpRight = "sharp_right"
    case uTurn = "u_turn", stepsUp = "steps_up", stepsDown = "steps_down"
}

struct Step: Codable, Sendable, Equatable {
    let i: Int
    let m: Double
    let turn: Turn
    let name: String
    let `class`: Int
    let exit: Int
    var exitRef: String?
    var destination: String?
    var speeds: [Speed]?
}

struct Speed: Codable, Sendable, Equatable {
    let m: Double
    let kmh: Int
    let assumed: Bool
}

struct NavStart: Encodable, Sendable {
    let route: Route
    let profile: Profile
}

struct Fix: Encodable, Sendable {
    let at: LatLon
    /// Meters.
    let acc: Double
    /// Unix time in milliseconds.
    let t: Int
    var speed: Double?
    var bearing: Double?
}

/// `e`: `turn`, `poi`, `off_route`, `back_on_route`, `weak_gps`, `arrived`.
struct NavEvent: Decodable, Sendable {
    let e: String
    var step: Int?
    var stage: Int?
    var distM: Double?
    var idx: Int?
}

struct NavView: Decodable, Sendable {
    let at: LatLon
    let bearing: Double
    let offRoute: Bool
    /// Index of the next step.
    let step: Int
    let stepDistM: Double
    let leftM: Double
    let leftS: Double
    let events: [NavEvent]
}
