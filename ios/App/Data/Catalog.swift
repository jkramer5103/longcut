// The catalogue of regions and what `region.json` says, the pure part of data/Regions.kt; the format is docs/CATALOG.md.
import Foundation

struct RegionFile: Codable, Hashable, Sendable {
    var name: String
    let size: Int64
    let sha256: String

    init(name: String, size: Int64, sha256: String = "") {
        self.name = name
        self.size = size
        self.sha256 = sha256
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        size = try c.decode(Int64.self, forKey: .size)
        sha256 = try c.decodeIfPresent(String.self, forKey: .sha256) ?? ""
    }
}

/// `region.json` of a package; in the catalogue the file names also carry `<id>-`.
struct RegionInfo: Codable, Sendable, Equatable {
    var id: String
    /// Language → name.
    var name: [String: String]
    var osmDate: String
    /// South, west, north, east; empty in old packages.
    var bbox: [Double]
    var format: Int
    var files: [RegionFile]
    /// ISO country code, only in the catalogue; for the order of the list.
    var country: String

    init(id: String, name: [String: String] = [:], osmDate: String = "", bbox: [Double] = [],
         format: Int = Catalog.graphFormat, files: [RegionFile] = [], country: String = "") {
        self.id = id
        self.name = name
        self.osmDate = osmDate
        self.bbox = bbox
        self.format = format
        self.files = files
        self.country = country
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent([String: String].self, forKey: .name) ?? [:]
        osmDate = try c.decodeIfPresent(String.self, forKey: .osmDate) ?? ""
        bbox = try c.decodeIfPresent([Double].self, forKey: .bbox) ?? []
        format = try c.decodeIfPresent(Int.self, forKey: .format) ?? Catalog.graphFormat
        files = try c.decodeIfPresent([RegionFile].self, forKey: .files) ?? []
        country = try c.decodeIfPresent(String.self, forKey: .country) ?? ""
    }

    var size: Int64 { files.reduce(0) { $0 + $1.size } }
    /// This app cannot read the package yet.
    var tooNew: Bool { format > Catalog.graphFormat }
    /// Whether this offer replaces an installed region of `date`; `changed`: a better search.bin may come with the same map date.
    func newerThan(_ date: String, _ changed: (RegionInfo) -> Bool) -> Bool {
        !tooNew && (osmDate > date || osmDate == date && changed(self))
    }
    func covers(_ at: LatLon) -> Bool {
        bbox.count == 4 && at[0] >= bbox[0] && at[0] <= bbox[2] && at[1] >= bbox[1] && at[1] <= bbox[3]
    }
    func label(_ language: String = appLanguage) -> String { name[language] ?? name["en"] ?? name.values.first ?? id }

    enum CodingKeys: String, CodingKey { case id, name, osmDate = "osm_date", bbox, format, files, country }
}

/// Raw value = string key. `newer`: only a newer app can read it. `gone`: the region is no longer in the catalogue.
enum LoadError: String, Error {
    case net = "region_err_net", space = "region_err_space", corrupt = "region_err_corrupt"
    case newer = "region_needs_app", gone = "region_err_gone"
}

enum Catalog {
    static let url = URL(string: "https://github.com/norobb/longcut/releases/download/regions/catalog.json")!
    /// The graph.bin version the bundled core reads (`format::MAGIC`).
    static let graphFormat = 2
    private static let catalogFormat = 1
    static let maxRegion: Int64 = 4 << 30
    static let maxCatalog = 256 * 1024

    private struct File: Decodable {
        let format: Int
        let regions: [RegionInfo]
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            format = try c.decode(Int.self, forKey: .format)
            regions = try c.decodeIfPresent([RegionInfo].self, forKey: .regions) ?? []
        }
        enum CodingKeys: String, CodingKey { case format, regions }
    }

    static func validId(_ id: String) -> Bool { id.wholeMatch(of: #/[a-z0-9_-]{1,64}/#) != nil }
    /// Allow list: only these names reach the disk, which rules out paths.
    static func validName(_ name: String) -> Bool {
        name.wholeMatch(of: #/graph\.bin|search\.bin|NOTICE|(map|relief)-[0-9-]{1,20}\.pmtiles/#) != nil
    }

    private static func valid(_ i: RegionInfo) -> Bool {
        validId(i.id) && (i.bbox.isEmpty || i.bbox.count == 4) && Set(i.files.map(\.name)).count == i.files.count
            && i.files.allSatisfy { f in
                validName(f.name) && (0...maxRegion).contains(f.size)
                    && (f.sha256.isEmpty || f.sha256.wholeMatch(of: #/[0-9a-f]{64}/#) != nil)
            }
            && i.size <= maxRegion
    }

    static func parseInfo(_ data: Data) throws -> RegionInfo {
        guard let info = try? JSONDecoder().decode(RegionInfo.self, from: data), valid(info) else { throw LoadError.corrupt }
        return info
    }

    /// Every entry is checked strictly; what needs a newer app stays visible without files.
    static func parse(_ data: Data) throws -> [RegionInfo] {
        guard data.count <= maxCatalog else { throw LoadError.corrupt }
        // The format first: a newer one may well not decode.
        struct Head: Decodable { let format: Int }
        guard let head = try? JSONDecoder().decode(Head.self, from: data) else { throw LoadError.corrupt }
        if head.format > catalogFormat { throw LoadError.newer }
        guard head.format == catalogFormat, let file = try? JSONDecoder().decode(File.self, from: data),
              Set(file.regions.map(\.id)).count == file.regions.count else { throw LoadError.corrupt }
        return try file.regions.map { region in
            var r = region
            guard validId(r.id) else { throw LoadError.corrupt }
            if r.tooNew {
                r.files = []
                return r
            }
            r.files = try r.files.map { f in
                guard f.name.hasPrefix("\(r.id)-") else { throw LoadError.corrupt }
                var f = f
                f.name.removeFirst(r.id.count + 1)
                return f
            }
            let complete = r.files.allSatisfy { !$0.sha256.isEmpty } && Set(r.files.map(\.name)).isSuperset(of: ["graph.bin", "search.bin"])
            guard valid(r), complete else { throw LoadError.corrupt }
            return r
        }
    }
}

struct MapFiles: Equatable {
    let id: String
    let map: URL
    var relief: URL?
}

struct Installed: Identifiable, Equatable {
    let info: RegionInfo
    let files: MapFiles?
    var id: String { info.id }
}
