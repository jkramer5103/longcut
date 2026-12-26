package io.github.norobb.longcut

import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.Seg
import io.github.norobb.longcut.map.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class GeoTest {
    // Gerade nach Norden, je Schritt gut 111 m.
    private val line = (0..4).map { listOf(38.84 + it * 0.001, 0.1) }
    private val at = running(line)
    private fun seg(i: Int, b: Int) = Seg(i, b, 0.0, 0.0, f = List(12) { 0 })
    private val route = Route(Kind.SCENIC, 300.0, at.last(), 0.0, 0.0, 50.0, line, listOf(seg(0, 20), seg(2, 90)))

    @Test fun theChosenVehicleStandsOnlyForADriverWithAHeading() {
        val here = listOf(38.84, 0.1)
        fun icon(bearing: Double?, vehicle: Boolean) = Regex(""""icon":"([^"]+)"""").find(meJson(Me(here, 5.0, bearing, vehicle)))!!.groupValues[1]
        assertEquals(VEHICLE, icon(90.0, true))
        assertEquals("me-dir", icon(90.0, false))
        assertEquals("me", icon(null, true))
    }

    @Test fun laenge() = assertEquals(444.8, at.last(), 0.5)

    @Test fun ausschnitt() {
        val c = cut(line, at, 50.0, 250.0)
        assertEquals(200.0, running(c).last(), 0.01)
        assertEquals(4, c.size)
        assertTrue(cut(line, at, 100.0, 100.0).isEmpty())
        assertEquals(line, cut(line, at, 0.0, at.last()))
    }

    private fun features(r: MapRoute) = Json.parseToJsonElement(routesJson(listOf(r))).jsonObject["features"]!!.jsonArray
        .map { it.jsonObject["properties"]!!.jsonObject.let { p -> p["role"]!!.jsonPrimitive.content to p["b"]?.jsonPrimitive?.int } }

    @Test fun pushStretchesOnlyWhenAsked() {
        val walk = route.copy(segs = listOf(seg(0, 20), seg(1, 20).copy(push = true), seg(2, 90)))
        assertEquals(listOf(line.subList(1, 3)), pushLines(walk))
        assertTrue(features(MapRoute(walk, true)).none { it.first == "push" })
        assertEquals(1, features(MapRoute(walk, true, push = true)).count { it.first == "push" })
    }

    @Test fun abschnitteUndFortschritt() {
        assertEquals(listOf("main" to 20, "main" to 90), features(MapRoute(route, true)))
        // Erscheinen: erst 100 m gezeichnet. Führung: 300 m gegangen.
        assertEquals(listOf("main" to 20), features(MapRoute(route, true, to = 100.0)))
        assertEquals(listOf("main" to 90, "done" to null), features(MapRoute(route, true, from = 300.0)))
        assertEquals(listOf("other" to null), features(MapRoute(route, false)))
    }

    @Test fun namenMitSonderzeichen() {
        val j = Json.parseToJsonElement(marksJson(listOf(Mark(line[0], "poi-park", "Café \"L'Hort\"\\"))))
        assertEquals("Café \"L'Hort\"\\", j.jsonObject["features"]!!.jsonArray[0].jsonObject["properties"]!!.jsonObject["name"]!!.jsonPrimitive.content)
    }
}
