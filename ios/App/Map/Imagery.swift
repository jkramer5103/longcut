// Free aerial images, the twin of map/Imagery.kt.
import Foundation

/// From bottom to top. `boxes`: west, south, east, north. Services that answer white instead of nothing outside their
/// country (Spain, Poland, Netherlands, Hamburg) are outlined tighter; who answers 404 (France, Czechia) lies above.
/// National aerials only from zoom 8: further out their rectangles and gaps show as straight edges over Sentinel-2.
/// shortcut: rectangles instead of borders; at borders a white stripe can remain.
struct Imagery {
    let id: String
    let url: String
    let maxZoom: Int
    let credit: String
    let boxes: [[Double]]
    var minZoom = 8
}

private let wms = "SERVICE=WMS&VERSION=1.1.1&REQUEST=GetMap&STYLES=&SRS=EPSG:3857&BBOX={bbox-epsg-3857}&WIDTH=256&HEIGHT=256&FORMAT=image/jpeg"

let IMAGERY: [Imagery] = [
    Imagery(id: "s2", url: "https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2020_3857/default/GoogleMapsCompatible/{z}/{y}/{x}.jpg", maxZoom: 14,
            credit: "Sentinel-2 cloudless 2020 by EOX, CC BY-NC-SA 4.0, modified Copernicus Sentinel data",
            boxes: [[-180, -85, 180, 85]], minZoom: 0),
    Imagery(id: "us", url: "https://basemap.nationalmap.gov/arcgis/rest/services/USGSImageryOnly/MapServer/tile/{z}/{y}/{x}", maxZoom: 16,
            credit: "USGS The National Map",
            boxes: [[-124.8, 24.5, -66.9, 49.4], [-168.0, 54.0, -130.0, 71.5], [-160.3, 18.9, -154.8, 22.3]]),
    Imagery(id: "pl", url: "https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/StandardResolution?LAYERS=Raster&\(wms)", maxZoom: 19,
            credit: "Geoportal.gov.pl, GUGiK",
            boxes: [[14.7, 51.0, 23.6, 54.3], [16.9, 50.3, 23.9, 51.0], [18.6, 49.8, 23.6, 50.3], [19.2, 49.4, 22.8, 49.8], [16.0, 54.3, 18.9, 54.8]]),
    Imagery(id: "cz", url: "https://ags.cuzk.gov.cz/arcgis1/rest/services/ORTOFOTO_WM/MapServer/tile/{z}/{y}/{x}", maxZoom: 19,
            credit: "ČÚZK", boxes: [[12.0, 48.5, 18.9, 51.1]]),
    Imagery(id: "nl", url: "https://service.pdok.nl/hwh/luchtfotorgb/wmts/v1_0/Actueel_orthoHR/EPSG:3857/{z}/{x}/{y}.jpeg", maxZoom: 19,
            credit: "PDOK, Beeldmateriaal Nederland, CC BY 4.0",
            boxes: [[3.35, 51.4, 6.0, 53.5], [5.0, 51.45, 6.8, 53.5], [5.65, 50.75, 6.05, 51.45]]),
    Imagery(id: "es", url: "https://www.ign.es/wmts/pnoa-ma?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=OI.OrthoimageCoverage&STYLE=default&TILEMATRIXSET=GoogleMapsCompatible&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&FORMAT=image/jpeg", maxZoom: 19,
            credit: "PNOA, CC BY 4.0 scne.es",
            boxes: [[-9.35, 42.15, -6.2, 43.85], [-6.2, 36.0, 4.4, 43.85], [-7.4, 36.0, -6.2, 38.0], [-7.0, 38.0, -6.2, 39.7], [-18.2, 27.5, -13.3, 29.5]]),
    Imagery(id: "fr", url: "https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=ORTHOIMAGERY.ORTHOPHOTOS&STYLE=normal&TILEMATRIXSET=PM&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&FORMAT=image/jpeg", maxZoom: 19,
            credit: "IGN, Licence Ouverte 2.0", boxes: [[-5.2, 41.3, 9.6, 51.1]]),
    Imagery(id: "hh", url: "https://geodienste.hamburg.de/wms_dop_zeitreihe_belaubt?LAYERS=dop_zeitreihe_belaubt&\(wms)", maxZoom: 19,
            credit: "Freie und Hansestadt Hamburg, LGV, dl-de/by-2-0", boxes: [[9.73, 53.40, 10.33, 53.67]]),
]

/// Whose pictures are to be seen in the view (south, west, north, east); what is fully hidden nobody names.
func imageryCredits(_ view: [Double], _ zoom: Double) -> [String] {
    let here = IMAGERY.filter { i in
        zoom >= Double(i.minZoom) && i.boxes.contains { $0[0] < view[3] && $0[2] > view[1] && $0[1] < view[2] && $0[3] > view[0] }
    }
    let covering = here.lastIndex { i in
        i.boxes.contains { $0[0] <= view[1] && $0[2] >= view[3] && $0[1] <= view[0] && $0[3] >= view[2] }
    }
    return here.dropFirst(covering ?? 0).map(\.credit)
}
