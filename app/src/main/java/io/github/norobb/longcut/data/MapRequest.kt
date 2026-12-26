package io.github.norobb.longcut.data

import kotlin.math.abs
import kotlin.math.roundToLong
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** `.github/workflows` of the repo reads this topic, builds the map and adds it to the catalogue. */
private const val MAP_REQUESTS = "https://ntfy.sh/longcut-map-requests"
private const val DAY_MS = 24 * 60 * 60 * 1000L

/** A map somebody asked for: exactly one of [at] and [q]. [time] is when it arrived and stays on the device. */
@Serializable
data class MapRequest(val at: List<Double>? = null, val q: String? = null, val time: Long = 0)

/** To 0.01 degrees, about a kilometre: the exact place never leaves the device. */
fun placeRequest(at: List<Double>) = MapRequest(at = at.map { (it * 100).roundToLong() / 100.0 })

// The workflow drops text with invisible characters, and a split emoji is one.
fun townRequest(typed: String) = clean(typed, 80).replace(Regex("\\p{C}"), "").trim().takeIf { it.length >= 2 }?.let { MapRequest(q = it) }

fun MapRequest.body(): String = buildJsonObject {
    if (at != null) putJsonArray("at") { at.forEach { add(it) } } else put("q", q)
}.toString()

/** Those that may not be asked again: younger than a day, and no region of the catalogue covers the place yet. */
fun openRequests(list: List<MapRequest>, now: Long, offers: List<RegionInfo>) =
    list.filter { r -> abs(now - r.time) < DAY_MS && (r.at == null || offers.none { it.covers(r.at) }) }

fun List<MapRequest>.has(r: MapRequest) = any { it.at == r.at && it.q.equals(r.q, ignoreCase = true) }

/** Blocking. False if it did not arrive. */
fun postMapRequest(r: MapRequest, url: String = MAP_REQUESTS): Boolean = post(url, r.body(), "Content-Type" to "application/json")
