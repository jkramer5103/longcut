package app.umweg.map

import androidx.compose.material3.ColorScheme
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import app.umweg.ui.RouteColors
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Absolute Pfade der Kacheldateien einer Region; `relief` darf fehlen. */
data class MapFiles(val id: String, val map: String, val relief: String?)

/** Farben der Karte: feste Naturtöne, zum Farbschema der App hin verschoben. */
data class MapColors(
    val dark: Boolean,
    val land: Color, val sea: Color, val water: Color, val shore: Color,
    val park: Color, val wood: Color, val sand: Color, val built: Color, val building: Color,
    val road: Color, val roadMajor: Color, val roadEdge: Color, val path: Color, val rail: Color,
    val text: Color, val textSoft: Color, val textWater: Color, val textPark: Color, val halo: Color,
    val shadow: Color, val light: Color,
)

fun mapColors(s: ColorScheme): MapColors {
    val dark = s.surface.luminance() < 0.5f
    // Ein Hauch der Akzentfarbe hält Karte und Bedienung zusammen, ohne Wasser und Wald umzufärben.
    fun nature(light: Long, night: Long) = lerp(Color(if (dark) night else light), s.primary, 0.07f)
    val land = if (dark) lerp(s.surfaceContainerLow, s.surfaceContainer, 0.5f) else s.surfaceContainerLow
    return MapColors(
        dark = dark,
        land = land,
        sea = nature(0xFFA9D3E4, 0xFF12303F),
        water = nature(0xFF9CCBE0, 0xFF173B4D),
        shore = nature(0xFF5E9FBA, 0xFF3F7F99),
        park = nature(0xFFCBE5BC, 0xFF1D3524),
        wood = nature(0xFFB2D7A6, 0xFF19301F),
        sand = nature(0xFFF1E2B5, 0xFF3D3726),
        built = lerp(land, s.onSurface, if (dark) 0.04f else 0.03f),
        building = lerp(land, s.onSurface, if (dark) 0.07f else 0.075f),
        road = if (dark) lerp(land, s.onSurface, 0.16f) else lerp(land, Color.White, 0.9f),
        roadMajor = lerp(land, s.onSurface, if (dark) 0.2f else 0.1f),
        roadEdge = lerp(land, s.onSurface, if (dark) 0.02f else 0.16f),
        path = nature(0xFF9A6A3A, 0xFFC79C6C),
        rail = lerp(land, s.onSurface, 0.22f),
        text = s.onSurface,
        textSoft = s.onSurfaceVariant,
        textWater = nature(0xFF2A6480, 0xFF8CC4DC),
        textPark = nature(0xFF2F6534, 0xFF9CCB9A),
        halo = land,
        shadow = if (dark) Color.Black else Color(0xFF4A5A60),
        light = if (dark) Color(0xFF8FA6AE) else Color.White,
    )
}

/** Deckkraft gehört in eigene Eigenschaften, deshalb hier nur RGB. */
fun Color.hex() = "#%06X".format(toArgb() and 0xFFFFFF)

private fun json(v: Any?): JsonElement = when (v) {
    is JsonElement -> v
    is Map<*, *> -> JsonObject(v.entries.associate { (k, x) -> k as String to json(x) })
    is List<*> -> JsonArray(v.map(::json))
    is Color -> JsonPrimitive(v.hex())
    is Number -> JsonPrimitive(v)
    is Boolean -> JsonPrimitive(v)
    else -> JsonPrimitive(v as String?)
}

private fun e(vararg x: Any) = listOf(*x)
private fun zoom(vararg stops: Any) = listOf("interpolate", listOf("exponential", 1.5), listOf("zoom")) + stops
private fun linear(vararg stops: Any) = listOf("interpolate", listOf("linear"), listOf("zoom")) + stops
private fun kind(vararg k: String) = e("in", e("get", "kind"), e("literal", k.toList()))
private fun detail(vararg k: String) = e("in", e("coalesce", e("get", "kind_detail"), ""), e("literal", k.toList()))
private fun all(vararg x: Any) = listOf("all") + x
private fun not(x: Any) = e("!", x)

private val alley = all(kind("minor_road", "other"), detail("service", "alley", "driveway", "parking_aisle"))

private const val REGULAR = "Noto Sans Regular"
private const val MEDIUM = "Noto Sans Medium"

/** Quellen, die [UmwegMap] zur Laufzeit füllt. */
const val SRC_ROUTES = "routes"
const val SRC_PLACES = "places"
const val SRC_ME = "me"

/**
 * Kartenstil aus dem Farbschema. Wege, Grün, Wasser und Küste stehen vorn, Autostraßen treten zurück.
 * Je Region ein eigenes Quellenpaar; `lang` wählt Ortsnamen, fehlt die Übersetzung, gilt der Name vor Ort.
 */
fun mapStyle(c: MapColors, r: RouteColors, regions: List<MapFiles>, lang: String): String {
    val sources = buildMap {
        for (id in listOf(SRC_ROUTES, SRC_PLACES, SRC_ME)) put(id, mapOf("type" to "geojson", "data" to mapOf("type" to "FeatureCollection", "features" to emptyList<Any>())))
        for (r in regions) {
            put("map-${r.id}", mapOf("type" to "vector", "url" to "pmtiles://file://${r.map}"))
            // Kodierung und Kachelgröße müssen im Stil stehen, sonst liest MapLibre falsche Höhen.
            r.relief?.let {
                put("relief-${r.id}", mapOf("type" to "raster-dem", "url" to "pmtiles://file://$it", "tileSize" to 512, "encoding" to "terrarium"))
            }
        }
    }
    val layers = listOf(mapOf("id" to "bg", "type" to "background", "paint" to mapOf("background-color" to c.land))) +
        ground(c).flatMap { l -> regions.map { l.at(it) } } +
        regions.filter { it.relief != null }.map { hillshade(c, it) } +
        ways(c).flatMap { l -> regions.map { l.at(it) } } +
        routes(r) + labels(c, lang).flatMap { l -> regions.map { l.at(it) } } + marks(c, r)
    return json(
        mapOf(
            "version" to 8,
            "glyphs" to "asset://fonts/{fontstack}/{range}.pbf",
            "sources" to sources,
            "layers" to layers,
        ),
    ).toString()
}

private fun Map<String, Any>.at(r: MapFiles) = this + mapOf("id" to "${this["id"]}@${r.id}", "source" to "map-${r.id}")

private fun layer(id: String, type: String, src: String, filter: Any?, paint: Map<String, Any>, layout: Map<String, Any> = emptyMap(), min: Number = 0) =
    buildMap {
        put("id", id); put("type", type); put("source-layer", src); put("paint", paint)
        if (filter != null) put("filter", filter)
        if (layout.isNotEmpty()) put("layout", layout)
        if (min != 0) put("minzoom", min)
    }

private fun fill(id: String, src: String, color: Color, filter: Any?, min: Number = 0, opacity: Any = 1) =
    layer(id, "fill", src, all(e("==", e("geometry-type"), "Polygon"), filter ?: true), mapOf("fill-color" to color, "fill-opacity" to opacity), min = min)

private fun ground(c: MapColors) = listOf(
    fill("urban", "landuse", c.built, kind("residential", "industrial", "commercial", "railway", "aerodrome", "hospital", "school", "university", "college", "military"), 9),
    fill("green", "landuse", c.park, kind("park", "garden", "grass", "meadow", "grassland", "golf_course", "cemetery", "allotments", "village_green", "recreation_ground", "nature_reserve", "national_park", "protected_area", "zoo", "scrub", "orchard", "farmland").let { all(it, not(kind("farmland", "orchard", "protected_area", "national_park"))) }),
    fill("reserve", "landuse", c.park, kind("national_park", "protected_area", "nature_reserve"), opacity = 0.45),
    fill("farm", "landuse", c.park, kind("farmland", "orchard"), opacity = 0.28),
    fill("wood", "landuse", c.wood, kind("wood", "forest")),
    fill("sand", "landuse", c.sand, kind("beach", "sand")),
    fill("square", "landuse", c.sand, kind("pedestrian"), 13, 0.45),
    fill("sea", "water", c.sea, null),
    layer("shore", "line", "water", all(e("==", e("geometry-type"), "Polygon"), kind("ocean", "lake", "water", "river")),
        mapOf("line-color" to c.shore, "line-width" to zoom(9, 0.4, 14, 1.2, 18, 2.5), "line-opacity" to 0.55), min = 9),
    layer("river", "line", "water", all(e("==", e("geometry-type"), "LineString"), not(e("==", e("get", "tunnel"), "yes"))),
        mapOf("line-color" to c.water, "line-width" to zoom(9, 0.5, 14, 2, 18, 8)),
        mapOf("line-cap" to "round", "line-join" to "round"), 9),
)

private fun hillshade(c: MapColors, r: MapFiles): Map<String, Any> = mapOf(
    "id" to "relief@${r.id}", "type" to "hillshade", "source" to "relief-${r.id}",
    // Knapp unter 0,5 rechnen manche Adreno-Treiber falsch; ab 15 stören Kachelnähte.
    "paint" to mapOf(
        "hillshade-exaggeration" to linear(8, 0.4, 13, 0.3, 15, 0.0),
        "hillshade-shadow-color" to c.shadow, "hillshade-highlight-color" to c.light, "hillshade-accent-color" to c.shadow,
    ),
    "maxzoom" to 15,
)

private fun ways(c: MapColors): List<Map<String, Any>> {
    val round = mapOf("line-cap" to "round", "line-join" to "round")
    // Alt- und Spielstraßen führt Protomaps als „other“.
    val small = all(kind("minor_road", "other"), not(alley))
    val major = kind("major_road", "medium_road")
    val stairs = detail("steps")
    // Fußwege, Radwege, Pfade: das, wofür die App da ist.
    val paths = all(kind("path"), not(stairs), not(detail("sidewalk", "crossing", "pier")))
    val plain = detail("footway")
    fun line(id: String, f: Any, color: Color, width: Any, min: Number, more: Map<String, Any> = emptyMap(), layout: Map<String, Any> = round) =
        layer(id, "line", "roads", f, mapOf("line-color" to color, "line-width" to width) + more, layout, min)
    return listOf(
        fill("building", "buildings", c.building, null, 13.5, linear(13.5, 0.0, 14.5, 1.0)),
        line("rail", kind("rail"), c.rail, zoom(10, 0.5, 18, 2.5), 11, mapOf("line-opacity" to 0.7)),
        line("ferry", kind("ferry"), c.shore, 1.2, 9, mapOf("line-dasharray" to e(3, 3)), emptyMap()),
        line("service", alley, c.road, zoom(14, 0.6, 18, 7), 14),
        line("minor-edge", small, c.roadEdge, zoom(12, 0.6, 14, 3, 18, 15), 13),
        line("minor", small, c.road, zoom(12, 0.4, 14, 2, 18, 13), 12),
        line("major-edge", major, c.roadEdge, zoom(9, 0.8, 14, 5, 18, 21), 11),
        line("major", major, c.roadMajor, zoom(8, 0.5, 14, 4, 18, 19), 8),
        line("highway", kind("highway"), c.roadMajor, zoom(6, 0.6, 14, 5, 18, 22), 6),
        line("path-edge", all(paths, not(plain)), c.land, zoom(13, 1.5, 16, 4, 18, 8), 14, mapOf("line-opacity" to 0.8)),
        // Gehwege liegen in Städten überall; sie bleiben zarter als Pfade, Rad- und Fußgängerwege.
        line("footway", all(paths, plain), c.path, zoom(13, 0.5, 16, 1.1, 18, 2.5), 13, mapOf("line-dasharray" to e(3, 2), "line-opacity" to linear(13, 0.3, 15, 0.6)), mapOf("line-join" to "round")),
        line("path", all(paths, not(plain)), c.path, zoom(12, 0.6, 14, 1.1, 16, 2, 18, 4), 12.5, mapOf("line-dasharray" to e(3, 1.6), "line-opacity" to linear(12.5, 0.4, 14, 0.9)), mapOf("line-join" to "round")),
        line("steps", all(kind("path"), stairs), c.path, zoom(14, 2, 18, 9), 14, mapOf("line-dasharray" to e(0.3, 0.3)), emptyMap()),
    )
}

private fun labels(c: MapColors, lang: String): List<Map<String, Any>> {
    val name = e("coalesce", e("get", "name:$lang"), e("get", "name"))
    fun text(id: String, src: String, f: Any?, size: Any, color: Color, min: Number, font: String = REGULAR, layout: Map<String, Any> = emptyMap()) =
        layer(id, "symbol", src, f,
            mapOf("text-color" to color, "text-halo-color" to c.halo, "text-halo-width" to 1.4),
            mapOf("text-field" to name, "text-font" to e(font), "text-size" to size, "text-max-width" to 8, "text-padding" to 6) + layout, min)
    val town = detail("city", "town", "village")
    val city = e(">=", e("coalesce", e("get", "population_rank"), 0), 9)
    val along = mapOf("symbol-placement" to "line", "symbol-spacing" to 320)
    return listOf(
        text("l-water", "water", e("==", e("geometry-type"), "Point"), linear(8, 11, 16, 15), c.textWater, 8, layout = mapOf("text-letter-spacing" to 0.08)),
        text("l-river", "water", e("==", e("geometry-type"), "LineString"), 12, c.textWater, 13, layout = along),
        text("l-way", "roads", kind("path"), linear(15, 11, 18, 14), c.path, 15, layout = along),
        text("l-street", "roads", kind("minor_road", "other", "major_road", "medium_road"), linear(14, 10.5, 18, 14), c.textSoft, 14.5, layout = along),
        text("l-park", "pois", kind("park", "garden", "nature_reserve", "beach", "forest", "wood", "zoo"), linear(12, 11, 17, 14), c.textPark, 13, MEDIUM),
        text("l-sight", "pois", kind("peak", "viewpoint", "attraction", "castle", "monument", "museum", "lighthouse"), linear(14, 11, 18, 13), c.textSoft, 15),
        text("l-quarter", "places", kind("neighbourhood", "macrohood"), linear(12, 11, 15, 14), c.textSoft, 12, layout = mapOf("text-letter-spacing" to 0.05)),
        text("l-hamlet", "places", all(kind("locality"), not(town)), linear(12, 11, 16, 14), c.textSoft, 12.5),
        text("l-town", "places", all(kind("locality"), town), e("interpolate", e("linear"), e("zoom"),
            8, e("case", city, 17, 12),
            14, e("case", city, 25, 18)),
            c.text, 6, MEDIUM, mapOf("symbol-sort-key" to e("-", 0, e("coalesce", e("get", "population_rank"), 0)))),
    )
}

/** Schönheit steckt doppelt in der Linie: Farbe und Breite. So bleibt sie ohne Farbsehen lesbar. */
private fun routes(c: RouteColors): List<Map<String, Any>> {
    fun width(plus: Number) = e("interpolate", e("exponential", 1.4), e("zoom")) +
        listOf(11 to 0.7, 15 to 1.0, 18 to 1.9).flatMap { (z, k) ->
            listOf(z, e("+", plus, e("*", k, e("interpolate", e("linear"), e("get", "b"), 25, 4.0, 50, 6.5, 80, 11.0))))
        }
    fun line(id: String, role: String, color: Any, width: Any, opacity: Number = 1) = mapOf(
        "id" to id, "type" to "line", "source" to SRC_ROUTES, "filter" to e("==", e("get", "role"), role),
        "layout" to mapOf("line-cap" to "round", "line-join" to "round"),
        "paint" to mapOf("line-color" to color, "line-width" to width, "line-opacity" to opacity),
    )
    val beauty = e("interpolate", e("linear"), e("get", "b"), 25, c.low, 50, c.mid, 80, c.high)
    return listOf(
        line("r-other-edge", "other", c.edge, zoom(11, 5, 15, 8, 18, 13), 0.9),
        line("r-other", "other", c.other, zoom(11, 2.5, 15, 4.5, 18, 8)),
        line("r-done", "done", c.other, zoom(11, 2.5, 15, 4.5, 18, 8), 0.6),
        line("r-edge", "main", c.edge, width(4)),
        line("r-main", "main", beauty, width(0)),
    )
}

private fun marks(c: MapColors, r: RouteColors): List<Map<String, Any>> = listOf(
    mapOf(
        "id" to "m-acc", "type" to "fill", "source" to SRC_ME, "filter" to e("==", e("geometry-type"), "Polygon"),
        "paint" to mapOf("fill-color" to c.shore, "fill-opacity" to 0.16),
    ),
    mapOf(
        "id" to "m-poi", "type" to "symbol", "source" to SRC_PLACES, "filter" to e("==", e("get", "role"), "poi"),
        "layout" to mapOf(
            "icon-image" to e("get", "icon"), "icon-allow-overlap" to true, "text-field" to e("get", "name"), "text-font" to e(MEDIUM),
            "text-size" to 12, "text-anchor" to "top", "text-offset" to e(0, 1.3), "text-optional" to true, "text-max-width" to 8,
        ),
        "paint" to mapOf("text-color" to c.text, "text-halo-color" to c.halo, "text-halo-width" to 1.6),
    ),
    mapOf(
        "id" to "m-me", "type" to "symbol", "source" to SRC_ME, "filter" to e("==", e("geometry-type"), "Point"),
        "layout" to mapOf(
            "icon-image" to e("get", "icon"), "icon-rotate" to e("get", "bearing"), "icon-rotation-alignment" to "map",
            "icon-allow-overlap" to true, "icon-ignore-placement" to true,
        ),
    ),
    mapOf(
        "id" to "m-pin", "type" to "symbol", "source" to SRC_PLACES, "filter" to e("==", e("get", "role"), "pin"),
        "layout" to mapOf("icon-image" to e("get", "icon"), "icon-anchor" to "bottom", "icon-allow-overlap" to true, "icon-ignore-placement" to true),
    ),
)
