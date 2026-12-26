// Map style from the PMTiles files of the installed regions; the compact twin of
// web/js/map.js and map/MapStyle.kt. Glyphs are those of the Android app.
import Foundation

private func e(_ x: Any...) -> [Any] { x }

func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
    func channel(_ shift: UInt32) -> UInt32 {
        let x = Double(a >> shift & 255), y = Double(b >> shift & 255)
        return UInt32((x + (y - x) * t).rounded()) << shift
    }
    return channel(16) | channel(8) | channel(0)
}

private func css(_ c: UInt32) -> String { String(format: "#%06X", c) }

/// GeoJSON sources that the view fills at run time.
let routeSource = "routes"
let placeSource = "places"
let pickSource = "pick"

enum MapStyle {
    static func json(dark: Bool, regions: [MapFiles]) -> String {
        let land = Sign.ground.hex(dark), ink = Sign.ink.hex(dark), water = Sign.water.hex(dark)
        let moss = Sign.moss.hex(dark), post = Sign.post.hex(dark), blaze = Sign.blaze.hex(dark)
        func on(_ t: Double) -> UInt32 { mix(land, ink, t) }
        let park = mix(land, mix(moss, 0x6DB33F, 0.35), dark ? 0.2 : 0.28)
        let road: UInt32 = dark ? on(0.16) : 0xFFFFFF
        let edge = on(dark ? 0.04 : 0.17)
        let name: [Any] = ["coalesce", e("get", "name:\(appLanguage)"), e("get", "name")]

        func zoom(_ stops: Double...) -> [Any] {
            let head: [Any] = ["interpolate", e("exponential", 1.5), e("zoom")]
            return head + stops.map { $0 as Any }
        }
        func kind(_ k: [String]) -> [Any] { e("in", e("get", "kind"), e("literal", k)) }
        func geometry(_ type: String) -> [Any] { e("==", e("geometry-type"), type) }
        func line(_ id: String, _ layer: String, _ filter: [Any], _ color: UInt32, _ width: Any, _ min: Double = 0, _ more: [String: Any] = [:]) -> [String: Any] {
            var paint: [String: Any] = ["line-color": css(color), "line-width": width]
            paint.merge(more) { $1 }
            return ["id": id, "type": "line", "source-layer": layer, "filter": filter, "minzoom": min,
                    "layout": ["line-cap": "round", "line-join": "round"], "paint": paint]
        }
        func fill(_ id: String, _ layer: String, _ filter: [Any], _ color: UInt32, _ min: Double = 0) -> [String: Any] {
            ["id": id, "type": "fill", "source-layer": layer, "filter": filter, "minzoom": min, "paint": ["fill-color": css(color)]]
        }
        func label(_ id: String, _ layer: String, _ filter: [Any], _ size: Double, _ color: UInt32, _ min: Double, _ weight: String = "Regular", _ more: [String: Any] = [:]) -> [String: Any] {
            var layout: [String: Any] = ["text-field": name, "text-font": e("National Park \(weight)"), "text-size": size, "text-max-width": 8, "text-padding": 8]
            layout.merge(more) { $1 }
            return ["id": id, "type": "symbol", "source-layer": layer, "filter": filter, "minzoom": min, "layout": layout,
                    "paint": ["text-color": css(color), "text-halo-color": css(land), "text-halo-width": 1.4]]
        }

        let small: [Any] = ["all", kind(["minor_road", "other"]), e("!", e("in", e("coalesce", e("get", "kind_detail"), ""), e("literal", ["service", "alley", "driveway", "parking_aisle"])))]
        let major = kind(["major_road", "medium_road", "highway"])
        let ground: [[String: Any]] = [
            fill("green", "landuse", kind(["park", "garden", "grass", "meadow", "cemetery", "recreation_ground", "golf_course", "nature_reserve", "national_park", "forest", "wood", "scrub", "village_green", "allotments"]), park),
            fill("sand", "landuse", kind(["beach", "sand", "pedestrian"]), mix(land, 0xE2B94A, dark ? 0.16 : 0.3)),
            fill("sea", "water", geometry("Polygon"), mix(land, water, dark ? 0.28 : 0.32)),
            line("river", "water", geometry("LineString"), mix(land, water, 0.4), zoom(10, 0.6, 16, 4), 10),
        ]
        let ways: [[String: Any]] = [
            fill("building", "buildings", geometry("Polygon"), on(dark ? 0.07 : 0.08), 13.5),
            line("ferry", "roads", kind(["ferry"]), mix(land, water, 0.7), 1.4, 9, ["line-dasharray": [3, 3]]),
            line("rail", "roads", kind(["rail"]), on(0.22), zoom(11, 0.5, 18, 2), 11),
            line("minor-edge", "roads", small, edge, zoom(12, 0.6, 14, 3, 18, 15), 13),
            line("minor", "roads", small, road, zoom(12, 0.4, 14, 2, 18, 13), 12),
            line("major-edge", "roads", major, edge, zoom(9, 0.8, 14, 5, 18, 21), 11),
            line("major", "roads", major, road, zoom(8, 0.5, 14, 4, 18, 19), 8),
            line("path", "roads", kind(["path"]), mix(land, ink, 0.55), zoom(13, 0.5, 16, 1.6, 18, 3.5), 13, ["line-dasharray": [2.5, 1.8], "line-opacity": 0.6]),
        ]
        let names: [[String: Any]] = [
            label("l-water", "water", geometry("Point"), 13, mix(water, ink, dark ? 0 : 0.15), 9),
            label("l-park", "pois", kind(["park", "garden", "beach", "nature_reserve"]), 13, mix(moss, ink, dark ? 0 : 0.1), 13.5, "Bold"),
            label("l-street", "roads", kind(["minor_road", "major_road", "medium_road", "path"]), 12, post, 15, "Regular", ["symbol-placement": "line"]),
            label("l-quarter", "places", kind(["neighbourhood", "macrohood"]), 13, post, 12),
            label("l-town", "places", kind(["locality"]), 16, ink, 8, "Bold"),
        ]

        // The yellow core grows with the beauty, as in the app.
        func beauty(_ plus: Double) -> [Any] {
            var width: [Any] = ["interpolate", e("exponential", 1.4), e("zoom")]
            for (z, k) in [(11.0, 0.65), (15.0, 1.0), (18.0, 1.9)] {
                width += [z, e("*", k, e("+", plus, e("interpolate", e("linear"), e("get", "b"), 20, 3, 45, 5, 80, 10)))]
            }
            return width
        }
        func route(_ id: String, _ role: String, _ color: UInt32, _ width: Any, _ opacity: Double = 1) -> [String: Any] {
            ["id": id, "type": "line", "source": routeSource, "filter": e("==", e("get", "role"), role),
             "layout": ["line-cap": "round", "line-join": "round"],
             "paint": ["line-color": css(color), "line-width": width, "line-opacity": opacity] as [String: Any]]
        }
        let routes: [[String: Any]] = [
            route("r-other-edge", "other", land, zoom(11, 4.5, 15, 7.5, 18, 12), 0.9),
            route("r-other", "other", post, zoom(11, 2, 15, 3.5, 18, 7)),
            route("r-done", "done", moss, zoom(11, 2.5, 15, 5, 18, 9)),
            route("r-edge", "main", ink, beauty(4.5)),
            route("r-main", "main", blaze, beauty(0)),
            // Only while asked for: where one has to push.
            route("r-push-edge", "push", land, zoom(11, 9, 15, 15, 18, 24)),
            route("r-push", "push", Sign.rowan.hex(dark), zoom(11, 5, 15, 9, 18, 16)),
        ]
        func mark(_ id: String, _ role: String, _ layout: [String: Any]) -> [String: Any] {
            var l: [String: Any] = ["icon-image": e("get", "icon"), "icon-allow-overlap": true]
            l.merge(layout) { $1 }
            return ["id": id, "type": "symbol", "source": placeSource, "filter": e("==", e("get", "role"), role), "layout": l]
        }
        var poi = mark("m-poi", "poi", [
            "text-field": e("get", "name"), "text-font": e("National Park Bold"), "text-size": 12, "text-anchor": "top",
            "text-offset": e(0, 1.3), "text-optional": true, "text-max-width": 8,
        ])
        poi["paint"] = ["text-color": css(ink), "text-halo-color": css(land), "text-halo-width": 1.6] as [String: Any]
        let pin = mark("m-pin", "pin", ["icon-anchor": "bottom", "icon-ignore-placement": true])

        let empty: [String: Any] = ["type": "geojson", "data": ["type": "FeatureCollection", "features": [Any]()] as [String: Any]]
        var sources: [String: Any] = [routeSource: empty, placeSource: empty, pickSource: empty]
        // The building chosen for a saved place.
        let pick: [[String: Any]] = [
            ["id": "pick-fill", "type": "fill", "source": pickSource, "paint": ["fill-color": css(blaze), "fill-opacity": 0.65] as [String: Any]],
            ["id": "pick-edge", "type": "line", "source": pickSource, "paint": ["line-color": css(ink), "line-width": 3] as [String: Any]],
        ]
        for r in regions {
            sources["map-\(r.id)"] = ["type": "vector", "url": "pmtiles://\(r.map.absoluteString)", "attribution": "© OpenStreetMap, Protomaps"]
            if let relief = r.relief {
                sources["relief-\(r.id)"] = ["type": "raster-dem", "url": "pmtiles://\(relief.absoluteString)", "tileSize": 512, "encoding": "terrarium"]
            }
        }
        // Layer by layer over all regions, so that no region paints over its neighbour.
        func each(_ layers: [[String: Any]]) -> [[String: Any]] {
            layers.flatMap { layer in
                regions.map { r in
                    var l = layer
                    l["id"] = "\(layer["id"]!)@\(r.id)"
                    l["source"] = "map-\(r.id)"
                    return l
                }
            }
        }
        let hills: [[String: Any]] = regions.filter { $0.relief != nil }.map { r in
            ["id": "relief@\(r.id)", "type": "hillshade", "source": "relief-\(r.id)", "maxzoom": 15,
             "paint": ["hillshade-exaggeration": zoom(8, 0.4, 13, 0.3, 15, 0), "hillshade-shadow-color": css(dark ? 0 : mix(ink, moss, 0.25))]]
        }
        var layers: [[String: Any]] = [["id": "bg", "type": "background", "paint": ["background-color": css(land)]]]
        layers += each(ground)
        layers += hills
        layers += each(ways)
        layers += pick
        layers += routes
        layers += each(names)
        layers += [poi, pin]
        let style: [String: Any] = ["version": 8, "glyphs": "asset://fonts/{fontstack}/{range}.pbf", "sources": sources, "layers": layers]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: style)) ?? Data(), as: UTF8.self)
    }
}
