// Where the installed regions lie, the twin of map/Coverage.kt.
import Foundation

/// South, west, north, east from the header of a PMTiles file (version 3, from byte 102: west, south, east, north in 1e-7 degrees).
func tileBounds(_ file: URL) -> [Double]? {
    guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
    defer { try? handle.close() }
    guard let head = try? handle.read(upToCount: 118), head.count == 118 else { return nil }
    let bytes = [UInt8](head)
    guard String(decoding: bytes[0..<7], as: UTF8.self) == "PMTiles", bytes[7] == 3 else { return nil }
    func degrees(_ at: Int) -> Double {
        let raw = (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[at + $1]) << UInt32(8 * $1) }
        return Double(Int32(bitPattern: raw)) / 1e7
    }
    return [degrees(106), degrees(102), degrees(114), degrees(110)]
}

/// Tiles from the net are only needed by a view that no region holds whole. `view` as `boxes`: south, west, north, east.
func needsOnline(_ view: [Double], _ boxes: [[Double]]) -> Bool {
    !boxes.contains { $0[0] <= view[0] && $0[1] <= view[1] && $0[2] >= view[2] && $0[3] >= view[3] }
}

/// Is a piece of a region in the view? Only then the map names its source.
func touches(_ view: [Double], _ boxes: [[Double]]) -> Bool {
    boxes.contains { $0[0] < view[2] && $0[2] > view[0] && $0[1] < view[3] && $0[3] > view[1] }
}

func boxesJson(_ boxes: [[Double]]) -> Data {
    collection(boxes.map { b in
        let s = b[0], w = b[1], n = b[2], e = b[3]
        return geoFeature("Polygon", [[[w, s], [e, s], [e, n], [w, n], [w, s]]], [:])
    })
}
