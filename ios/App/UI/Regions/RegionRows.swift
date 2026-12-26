// The rows of the regions page, the pure part of ui/regions/Regions.kt.
import Foundation

struct RegionRow: Identifiable, Equatable {
    let id: String
    var name: String
    var date: String
    var size: Int64
    var installed: Bool
    /// The release holds a newer state.
    var newer = false
    /// Loading it would only work with a newer app.
    var needsApp = false
    var load: Load? = nil
    /// The position lies in this region.
    var here = false
    /// Middle of the region, where "to the map" goes; nil for packages without a box.
    var middle: LatLon? = nil
}

/// The region under `at` first, then the installed ones, then by distance to `at`, or without one those in `country`.
func regionRows(
    _ installed: [Meta], sizeOf: (String) -> Int64, offers: [RegionInfo], loads: [String: Load],
    at: LatLon? = nil, country: String = "", changed: (RegionInfo) -> Bool = { _ in false }
) -> [RegionRow] {
    var ids: [String] = []
    for id in installed.map(\.id) + offers.map(\.id) + loads.keys.sorted() where !ids.contains(id) { ids.append(id) }
    let rows: [RegionRow] = ids.map { id in
        let have = installed.first { $0.id == id }
        let offer = offers.first { $0.id == id }
        let load = loads[id]
        let box: [Double]? = [offer?.bbox, have?.bbox].compactMap { $0 }.first { $0.count == 4 }
        var row = RegionRow(
            id: id,
            name: offer?.label() ?? have?.name ?? load?.name ?? id,
            date: have?.osmDate ?? offer?.osmDate ?? "",
            size: have != nil ? sizeOf(id) : offer?.size ?? load?.total ?? 0,
            installed: have != nil,
            load: load
        )
        if let have, let offer { row.newer = offer.newerThan(have.osmDate, changed) }
        if let offer, offer.tooNew { row.needsApp = have.map { offer.osmDate > $0.osmDate } ?? true }
        if let at, let box { row.here = at[0] >= box[0] && at[0] <= box[2] && at[1] >= box[1] && at[1] <= box[3] }
        row.middle = box.map { [($0[0] + $0[2]) / 2, ($0[1] + $0[3]) / 2] }
        return row
    }
    func far(_ r: RegionRow) -> Double {
        guard let at else {
            return !country.isEmpty && offers.contains { $0.id == r.id && $0.country == country } ? 0 : 1
        }
        guard let m = r.middle else { return .greatestFiniteMagnitude }
        let east = (m[1] - at[1] + 540).truncatingRemainder(dividingBy: 360) - 180
        return hypot(m[0] - at[0], east * cos(at[0] * .pi / 180))
    }
    return rows.sorted { a, b in
        if a.here != b.here { return a.here }
        if a.installed != b.installed { return a.installed }
        let (fa, fb) = (far(a), far(b))
        if fa != fb { return fa < fb }
        return a.name < b.name
    }
}
