// The catalogue of regions, the pure part of data/Regions.kt; the format is docs/CATALOG.md.
import Foundation

struct RegionFile: Codable, Sendable, Equatable {
    var name: String
    let size: Int64
    let sha256: String
}

struct RegionInfo: Codable, Sendable, Equatable {
    let id: String
    let name: [String: String]
    var osmDate: String?
    let bbox: [Double]
    let format: Int
    var files: [RegionFile]

    var size: Int64 { files.reduce(0) { $0 + $1.size } }
    var label: String { name[appLanguage] ?? name["en"] ?? name.values.first ?? id }
    func covers(_ at: LatLon) -> Bool {
        bbox.count == 4 && at[0] >= bbox[0] && at[0] <= bbox[2] && at[1] >= bbox[1] && at[1] <= bbox[3]
    }

    enum CodingKeys: String, CodingKey { case id, name, osmDate = "osm_date", bbox, format, files }
}

/// Raw value = string key.
enum LoadError: String, Error {
    case net = "region_err_net", space = "region_err_space", corrupt = "region_err_corrupt"
    case newer = "region_needs_app", listNewer = "region_list_newer", listBroken = "region_list_broken"
}

enum Catalog {
    static let url = URL(string: "https://github.com/norobb/longcut/releases/download/regions/catalog.json")!
    /// The graph.bin version the bundled core reads (`format::MAGIC`).
    static let graphFormat = 2

    private struct File: Decodable { let format: Int; let regions: [RegionInfo] }

    /// Every entry is checked strictly: ids and file names become paths.
    static func parse(_ data: Data) throws -> [RegionInfo] {
        guard data.count <= 256 * 1024, let file = try? JSONDecoder().decode(File.self, from: data) else {
            throw LoadError.listBroken
        }
        guard file.format == 1 else { throw file.format > 1 ? LoadError.listNewer : .listBroken }
        guard Set(file.regions.map(\.id)).count == file.regions.count else { throw LoadError.listBroken }
        return try file.regions.map { region in
            var r = region
            guard r.id.wholeMatch(of: #/[a-z0-9_-]{1,64}/#) != nil else { throw LoadError.listBroken }
            if r.format > graphFormat {
                r.files = []
                return r
            }
            r.files = try r.files.map { f in
                guard f.name.hasPrefix("\(r.id)-") else { throw LoadError.listBroken }
                var f = f
                f.name.removeFirst(r.id.count + 1)
                guard f.name.wholeMatch(of: #/graph\.bin|search\.bin|NOTICE|(map|relief)-[0-9-]{1,20}\.pmtiles/#) != nil,
                      f.sha256.wholeMatch(of: #/[0-9a-f]{64}/#) != nil, (0...(4 << 30)).contains(f.size)
                else { throw LoadError.listBroken }
                return f
            }
            let names = Set(r.files.map(\.name))
            guard r.bbox.count == 4, names.count == r.files.count, names.isSuperset(of: ["graph.bin", "search.bin"])
            else { throw LoadError.listBroken }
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
