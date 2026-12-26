package io.github.norobb.longcut.ui.welcome

import io.github.norobb.longcut.core.Core
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Place
import io.github.norobb.longcut.core.PlacesReq

private val SCENIC = listOf(
    "viewpoint", "beach", "park", "castle", "water", "bay", "peak", "monument", "ruins", "attraction", "lighthouse", "waterfall", "nature_reserve", "square",
)
private const val MAX_PLACES = 60
private const val MAX_AWAY_M = 10_000.0

/** Je Liste der Reihe nach, damit nicht eine Art alle Plätze füllt. */
fun <T> roundRobin(lists: List<List<T>>, max: Int): List<T> =
    (0 until (lists.maxOfOrNull { it.size } ?: 0)).asSequence().flatMap { i -> lists.asSequence().mapNotNull { it.getOrNull(i) } }.take(max).toList()

/** Sehenswertes mit Namen rund um `at`, für die Auswahl durch den KI-Anbieter. */
suspend fun around(core: Core, at: LatLon, now: Long, tzS: Int): List<Place> = roundRobin(
    SCENIC.map { cat ->
        try {
            core.places(PlacesReq(at, cat, time = now, tzS = tzS, limit = 20))
        } catch (_: CoreError) {
            emptyList()
        }.filter { it.name.isNotBlank() && (it.distM ?: 0.0) <= MAX_AWAY_M }.distinctBy { it.name }
    },
    MAX_PLACES,
)
