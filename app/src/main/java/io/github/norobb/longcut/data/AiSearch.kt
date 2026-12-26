package io.github.norobb.longcut.data

import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Open
import io.github.norobb.longcut.core.Place
import io.github.norobb.longcut.core.PlacesReq
import io.github.norobb.longcut.core.SearchReq
import io.github.norobb.longcut.map.meters
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope

/** The AI search for the text [q]; `hits` null = not answered. */
data class AiSearch(val q: String, val busy: Boolean = false, val say: String = "", val hits: List<AiHit>? = null, val error: AiError? = null)

data class AiHit(val hit: Hit, val open: Open? = null)

/** Words with a letter in them: coordinates and house numbers do not count. */
fun wordCount(q: String) = q.split(Regex("\\s+")).count { w -> w.any(Char::isLetter) }

private val STREET_ENDS = listOf("straße", "strasse", "weg", "platz", "gasse")

/**
 * A sentence or a question, worth asking the AI about unprompted: a question mark, or four words and more that are
 * not an address. shortcut: a place name of four words passes too; it costs one request and the map's hits stay.
 */
fun isSentence(q: String): Boolean {
    val n = wordCount(q)
    if (n < 2) return false
    if ('?' in q || '¿' in q) return true
    val words = folded(q).split(Regex("[^\\p{L}]+")).filter { it.isNotEmpty() }
    val street = words.any { w -> w in STREETS || STREET_ENDS.any { w.endsWith(it) } }
    return n >= 4 && words.firstOrNull() !in STREETS && !(street && houseNumber(q) != null)
}

/** Category names that are OSM values as well, or stand for one. Others go to Photon unfiltered. */
private val PHOTON_VALUES = ("cafe restaurant fast_food bar ice_cream bakery supermarket fuel parking mall pharmacy hospital toilets " +
    "drinking_water fountain museum gallery theatre cinema castle lighthouse tower ruins monument zoo theme_park viewpoint beach " +
    "bay peak park nature_reserve hotel hostel townhall police bank library school university kindergarten embassy bench playground " +
    "cemetery spring waterfall attraction cape island").split(' ').associateWith { it } +
    mapOf("post" to "post_office", "bike_shop" to "bicycle", "market" to "marketplace", "campsite" to "camp_site", "charging" to "charging_station", "doctor" to "doctors")

fun photonTag(kind: String) = if ('=' in kind) kind.replace('=', ':') else PHOTON_VALUES[kind]?.let { ":$it" }

/** Where an understood search is looked up; fakes in tests. No source may throw for "nothing there". */
class AiSources(
    val search: suspend (SearchReq) -> List<Hit>,
    val places: suspend (PlacesReq) -> List<Place>,
    /** Opening state of a hit with an id. */
    val place: suspend (id: String, time: Long, tzS: Int) -> Place?,
    val title: (Place) -> String,
    /** Null with online search off. */
    val photon: (suspend (q: String, near: LatLon?, tag: String?) -> List<Hit>)?,
)

/** How far from the town or from oneself a hit may lie. */
private const val RADIUS_M = 15_000.0
private const val MAX_HITS = 20
private const val SAME_M = 150.0
/** Text, category, web. */
private val WEIGHT = intArrayOf(3, 1, 2)

/** The town's centre: the own map first, then the web, then whatever the map has in full. */
private suspend fun townAt(name: String, near: LatLon?, from: AiSources): LatLon? {
    val local = from.search(SearchReq(name, near, 5)).filter { !it.partial }
    return (local.firstOrNull { it.kind == "place" } ?: from.photon?.invoke(name, near, null)?.firstOrNull() ?: local.firstOrNull())?.at
}

/**
 * [around] stands in without a position. The answer is the map's: places of the kind near the town, the map search
 * for each text and, with online search on, Photon for the same texts.
 */
suspend fun lookUp(u: Understood, here: LatLon?, around: LatLon?, now: Long, tzS: (LatLon) -> Int, from: AiSources): List<AiHit> = coroutineScope {
    val center = if (u.place.isEmpty()) here ?: around else townAt(u.place, here ?: around, from)
    fun near(at: LatLon) = center == null || meters(center, at) <= RADIUS_M
    val category = async {
        if (u.kind.isEmpty() || center == null) return@async emptyList()
        from.places(PlacesReq(center, u.kind, now.takeIf { u.openNow }, now, tzS(center), MAX_HITS))
            .filter { near(it.at) }.map { AiHit(Hit(from.title(it), it.area, it.kind, it.at, id = it.id), it.open) }
    }
    val text = u.queries.map { q -> async { from.search(SearchReq(q, center, 10)) } }
    val web = u.queries.map { q -> async { from.photon?.invoke(q, center, photonTag(u.kind)).orEmpty() } }
    val local = text.awaitAll().flatten()
        // With a kind asked for, a street or town of that name is not what was meant.
        .filter { !it.partial && near(it.at) && (u.kind.isEmpty() || it.kind !in setOf("street", "address", "place")) }
        .map { h -> AiHit(h, h.id?.let { from.place(it, now, tzS(h.at))?.open }) }
    val online = web.awaitAll().flatten().filter { near(it.at) }.map { AiHit(it) }
    fun open(list: List<AiHit>) = if (u.openNow) list.filter { it.open != Open.CLOSED } else list
    // Nearest to the town first, but the distance shown is from where one is, as for every other hit.
    merge(open(local), category.await(), open(online), center).map { h -> h.copy(hit = h.hit.copy(distM = here?.let { meters(it, h.hit.at) })) }
}

/**
 * One list without doubles (same name within 150 m), best fit first: what the words found in the own map counts more
 * than what they found online, and that more than having the kind only; what two sources know adds up. Among equals
 * the nearest to [center].
 */
fun merge(text: List<AiHit>, category: List<AiHit>, web: List<AiHit>, center: LatLon?): List<AiHit> {
    class Entry(var hit: AiHit) { val sources = mutableSetOf<Int>() }
    val all = mutableListOf<Entry>()
    listOf(text, category, web).forEachIndexed { source, list ->
        for (h in list) {
            val entry = all.firstOrNull { folded(it.hit.hit.name) == folded(h.hit.name) && meters(it.hit.hit.at, h.hit.at) <= SAME_M }
                ?: Entry(h).also { all += it }
            entry.sources += source
            if (entry.hit.open == null) entry.hit = entry.hit.copy(open = h.open)
        }
    }
    return all.sortedWith(
        compareByDescending<Entry> { e -> e.sources.sumOf { WEIGHT[it] } }
            .thenBy { e -> center?.let { meters(it, e.hit.hit.at) } ?: 0.0 },
    ).take(MAX_HITS).map { it.hit }
}
