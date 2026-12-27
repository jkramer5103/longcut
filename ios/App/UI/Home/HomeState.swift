// Which hint the home screen shows, the twin of ui/home/HomeState.kt.
import Foundation

/// How things stand with the position.
enum Access: Equatable { case ask, blocked, approximate, off, searching, found }

/// At most one hint at a time; the order here is the precedence.
enum Notice: Hashable { case noRegion, ask, blocked, approximate, off, searching, outside, inaccurate, longPress }

func access(fine: Bool, coarse: Bool, blocked: Bool, enabled: Bool, hasFix: Bool) -> Access {
    if !fine && coarse { return .approximate }
    if !fine { return blocked ? .blocked : .ask }
    if !enabled { return .off }
    return hasFix ? .found : .searching
}

/// From this accuracy in metres the dot on the map is only an area.
let INACCURATE_M = 100.0

/// `regions == nil`: not read yet, so claim nothing.
func notice(_ access: Access, _ here: Fix?, _ regions: [Meta]?, _ dismissed: Set<Notice>, live: Bool = false) -> Notice? {
    var all: [Notice] = []
    // Manual starts need neither location permission nor regional coverage.
    if live {
        guard access == .found, let here, here.acc > INACCURATE_M, !dismissed.contains(.inaccurate) else { return nil }
        return .inaccurate
    }
    if regions?.isEmpty == true { all.append(.noRegion) }
    switch access {
    case .ask: all.append(.ask)
    case .blocked: all.append(.blocked)
    case .approximate: all.append(.approximate)
    case .off: all.append(.off)
    case .searching: all.append(.searching)
    case .found: break
    }
    if access == .found, let here, let regions, !regions.isEmpty, !regions.contains(where: { $0.covers(here.at) }) { all.append(.outside) }
    if access == .found, let here, here.acc > INACCURATE_M { all.append(.inaccurate) }
    if let regions, !regions.isEmpty { all.append(.longPress) }
    return all.first { !dismissed.contains($0) }
}
