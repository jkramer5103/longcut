package io.github.norobb.longcut.data

import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.LatLon
import java.io.IOException
import java.net.URLEncoder
import java.text.Normalizer
import java.util.Locale
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

enum class Source(val title: String) { PHOTON("Photon"), CARTO("CartoCiudad") }

data class OnlineHit(val hit: Hit, val source: Source)

/** Straßenarten stehen je Sprache anders in der Karte und sagen nichts darüber, ob der Treffer passt. */
internal val STREETS = setOf("calle", "carrer", "avenida", "avinguda", "plaza", "placa", "camino", "cami", "street", "road", "avenue", "strasse", "straße", "platz", "weg")

internal fun folded(s: String) = Normalizer.normalize(s.lowercase(Locale.ROOT), Normalizer.Form.NFD).replace(Regex("\\p{M}"), "")

/**
 * Nur wenn die eigenen Karten nichts Passendes haben: nichts, die Hausnummer fehlt, oder ein längeres Wort
 * der Eingabe steht in keinem der ersten Treffer. Die unscharfe Suche findet sonst immer irgendetwas.
 */
fun needsOnline(q: String, local: List<Hit>): Boolean {
    val first = local.firstOrNull() ?: return true
    if (first.missing != null || first.partial) return true
    if (first.kind == "coordinate") return false
    val top = local.take(3)
    // Eine Art wie „Strand“: lauter Gleiches, auch wenn keiner so heißt.
    if (top.size > 1 && first.kind !in setOf("address", "street", "place") && top.all { it.kind == first.kind }) return false
    val names = top.map { folded("${it.name} ${it.area}") }
    return words(q).any { w -> names.none { w in it } }
}

private fun words(q: String) = folded(q).split(Regex("[^\\p{L}]+")).filter { it.length >= 4 && it !in STREETS }

/** Every telling word of [q] stands in the name or area of [h]: safe to open on enter. */
fun covers(q: String, h: Hit) = folded("${h.name} ${h.area}").let { n -> words(q).all { it in n } }

/** Grobe Gegend für die Anfrage: auf 0,1° gerundet. */
fun coarse(at: LatLon): LatLon = at.map { (it * 10).roundToInt() / 10.0 }

/** Spanien mit Balearen, sowie die Kanaren. */
fun inSpain(at: LatLon) = at[0] in 35.9..43.9 && at[1] in -9.4..4.4 || at[0] in 27.5..29.5 && at[1] in -18.3..-13.3

private fun enc(s: String) = URLEncoder.encode(s, "UTF-8")

/** [tag] narrows to an OSM tag as Photon writes it, `shop:butcher` or `:restaurant`. */
fun photonUrl(q: String, near: LatLon?, lang: String, limit: Int = 6, tag: String? = null) = buildString {
    append("https://photon.komoot.io/api?q=").append(enc(q)).append("&limit=").append(limit)
    tag?.let { append("&osm_tag=").append(enc(it)) }
    near?.let { coarse(it) }?.let { append("&lat=").append(it[0]).append("&lon=").append(it[1]) }
    // Andere Sprachen lehnt der Dienst ab; ohne Angabe kommen die Namen am Ort.
    if (lang in setOf("de", "en", "fr")) append("&lang=").append(lang)
}

/** Kommas verwirren den Dienst: ohne „Calle“ fände er dann keine Hausnummer. */
fun cartoUrl(q: String) = "https://www.cartociudad.es/geocoder/api/geocoder/candidates?limit=10&q=" + enc(q.replace(Regex("[,\\s]+"), " ").trim())

private val HOUSE = Regex("""(?<![\p{L}\d])(\d{1,4})(?:\s?[-/]?\s?([A-Za-z]))?(?![\p{L}\d])""")

/** Die letzte Hausnummer der Eingabe mit Zusatz, etwa „10D“. */
fun houseNumber(q: String): Pair<Int, String>? =
    HOUSE.findAll(q).lastOrNull()?.let { it.groupValues[1].toInt() to it.groupValues[2].uppercase(Locale.ROOT) }

private val JsonElement?.obj get() = this as? JsonObject
private val JsonElement?.str get() = (this as? JsonPrimitive)?.takeIf { it.isString }?.content
private val JsonElement?.num get() = (this as? JsonPrimitive)?.takeUnless { it.isString }?.content?.toDoubleOrNull()

private fun point(lat: Double?, lon: Double?): LatLon? =
    if (lat != null && lon != null && lat in -90.0..90.0 && lon in -180.0..180.0 && (lat != 0.0 || lon != 0.0)) listOf(lat, lon) else null

private val SIGHTS = setOf(
    "beach", "bay", "viewpoint", "peak", "park", "nature_reserve", "water", "castle", "lighthouse", "museum", "church", "monument", "ruins", "attraction",
    "cafe", "restaurant", "fast_food", "bar", "bakery", "supermarket", "pharmacy", "toilets", "station", "waterfall",
)

fun parsePhoton(bytes: ByteArray, number: Pair<Int, String>? = null): List<Hit> {
    val root = runCatching { Json.parseToJsonElement(bytes.decodeToString()) }.getOrNull().obj
    return (root?.get("features") as? JsonArray).orEmpty().mapNotNull { f ->
        val c = f.obj?.get("geometry").obj?.get("coordinates") as? JsonArray ?: return@mapNotNull null
        val at = point(c.getOrNull(1).num, c.getOrNull(0).num) ?: return@mapNotNull null
        val p = f.obj?.get("properties").obj ?: return@mapNotNull null
        fun text(k: String) = clean(p[k].str).ifEmpty { null }
        val address = listOfNotNull(text("street"), text("housenumber")).joinToString(" ").ifEmpty { null }
        val numbered = number != null && text("housenumber")?.let(::houseNumber) == number && text("street") != null
        val name = (if (numbered) address else text("name") ?: address) ?: return@mapNotNull null
        val value = text("osm_value")
        val kind = when {
            numbered -> "address"
            text("type") == "street" -> "street"
            value in SIGHTS -> value!!
            text("name") == null || text("type") == "house" && text("name") == address -> "address"
            else -> "place"
        }
        val area = listOfNotNull(
            address?.takeIf { it != name }, text("city") ?: text("district") ?: text("county"), text("country"),
        ).distinct().joinToString(", ")
        Hit(name, clean(area), kind, at, countryCode = text("countrycode"))
    }
}

/** „CALLE MARQUES DE CAMPO 10“ → „Calle Marques de Campo 10“; das letzte Wort kann ein Hauszusatz sein. */
private fun titled(s: String) = s.lowercase(Locale.ROOT).split(' ').let { words ->
    words.mapIndexed { i, w ->
        if (i in 1 until words.lastIndex && w in setOf("de", "del", "la", "las", "el", "els", "les", "dels", "y", "i")) w
        else w.replaceFirstChar { it.uppercase(Locale.ROOT) }
    }.joinToString(" ")
}

/**
 * Nur Hausnummern mit der gefragten Zahl: der Dienst antwortet sonst mit beliebigen Nachbarn.
 * Gibt es den Zusatz nicht, bleiben alle mit derselben Zahl zur Wahl (10, 10 A).
 */
fun parseCarto(bytes: ByteArray, wanted: Pair<Int, String>, near: LatLon?): List<Hit> {
    val list = runCatching { Json.parseToJsonElement(bytes.decodeToString()) }.getOrNull() as? JsonArray ?: return emptyList()
    val found = list.mapNotNull { e ->
        val o = e.obj ?: return@mapNotNull null
        if (o["type"].str != "portal" || o["portalNumber"].num?.toInt() != wanted.first) return@mapNotNull null
        val at = point(o["lat"].num, o["lng"].num) ?: return@mapNotNull null
        val muni = clean(o["muni"].str)
        val ext = clean(o["extension"].str, 4).uppercase(Locale.ROOT)
        ext to Hit(titled(clean(o["address"].str).substringBeforeLast(',')), muni, "address", at, countryCode = "ES")
    }
    val exact = found.filter { it.first == wanted.second }
    return (exact.ifEmpty { found.sortedBy { it.first } }).map { it.second }
        .sortedBy { h -> near?.let { hypot(h.at[0] - it[0], (h.at[1] - it[1]) * cos(Math.toRadians(it[0]))) } ?: 0.0 }.take(5)
}

/**
 * Fragt Photon und für Spanien auch CartoCiudad. Blockiert; wirft, wenn keine Quelle geantwortet hat.
 * [local] liefert den Ort, den CartoCiudad in der Anfrage braucht.
 */
fun online(q: String, near: LatLon?, lang: String, local: List<Hit> = emptyList(), fetch: (String) -> ByteArray? = { get(it) }): List<OnlineHit> {
    var answered = false
    fun ask(url: String) = try { fetch(url).also { answered = true } } catch (e: IOException) { null }
    val number = houseNumber(q)
    // Keep local street spellings when matching a house number.
    val url = if (number == null) photonUrl(q, near, lang) else photonUrl(q, near, "", limit = 12)
    val photon = ask(url)?.let { parsePhoton(it, number) }.orEmpty()
    val spain = near?.let(::inSpain) == true || photon.firstOrNull()?.let { inSpain(it.at) } == true || local.firstOrNull()?.let { inSpain(it.at) } == true
    val carto = if (number == null || !spain) emptyList() else {
        // Nur die Gemeinde: mit dem Ortsteil davor („la Xara, Dénia“) sucht der Dienst am falschen Ende.
        val town = local.firstOrNull()?.takeIf { it.missing != null }?.area?.substringAfterLast(',')?.trim().orEmpty()
        val full = if (town.isEmpty() || q.contains(town, ignoreCase = true)) q else "$q $town"
        ask(cartoUrl(full))?.let { parseCarto(it, number, near ?: local.firstOrNull()?.at) }.orEmpty()
    }
    if (!answered) throw IOException("offline")
    // Amtliche Hausnummern zuerst.
    // Eine Straße kommt je Abschnitt einmal, gleichnamige Läden an zwei Orten bleiben beide.
    val exact = photon.filter { number != null && it.kind == "address" && houseNumber(it.name) == number && covers(q, it) }
    val distinct = (exact + photon).distinctBy { if (it.kind == "street" || it.kind == "address") it.name to it.area else it.at }.take(6)
    return carto.map { OnlineHit(it, Source.CARTO) } + distinct.map { OnlineHit(it, Source.PHOTON) }
}
