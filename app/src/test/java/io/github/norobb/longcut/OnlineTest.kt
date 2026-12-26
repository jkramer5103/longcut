package io.github.norobb.longcut

import io.github.norobb.longcut.data.covers
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.data.OnlineHit
import io.github.norobb.longcut.ui.search.Ordered
import io.github.norobb.longcut.ui.search.Web
import io.github.norobb.longcut.ui.search.exactOnline
import io.github.norobb.longcut.ui.search.order
import io.github.norobb.longcut.data.Source
import io.github.norobb.longcut.data.cartoUrl
import io.github.norobb.longcut.data.houseNumber
import io.github.norobb.longcut.data.needsOnline
import io.github.norobb.longcut.data.online
import io.github.norobb.longcut.data.parseCarto
import io.github.norobb.longcut.data.parsePhoton
import io.github.norobb.longcut.data.photonUrl
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

private val PHOTON = """{"features":[
 {"geometry":{"coordinates":[0.1064,38.8426]},"properties":{"name":"Castell de Dénia","osm_value":"castle","type":"house","city":"Dénia","country":"Spain"}},
 {"geometry":{"coordinates":[0.11,38.84]},"properties":{"street":"Carrer Major","housenumber":"3","type":"house","city":"Dénia"}},
 {"geometry":{"coordinates":[999,38.84]},"properties":{"name":"kaputt"}},
 {"geometry":{"coordinates":[0.1,38.8]},"properties":{}},
 7]}""".encodeToByteArray()

private fun portal(number: Int, ext: String, lat: Double = 38.84, type: String = "portal") =
    """{"type":"$type","address":"CALLE DE LA PRUEBA $number$ext, Villa","portalNumber":$number,"extension":"$ext","muni":"Villa","lat":$lat,"lng":0.1}"""

class OnlineTest {
    @Test fun theAskedAddressFoundOnlineComesFirst() {
        val at = listOf(53.55, 9.99)
        fun web(name: String, area: String = "Hamburg", kind: String = "address") = OnlineHit(Hit(name, area, kind, at), Source.PHOTON)
        val local = listOf(Hit("Jungfernstieg 7", "Neustadt, Hamburg", "address", at, missing = "3a"))
        val neighbour = web("Jungfernstieg 3")
        val exact = web("Jungfernstieg 3a")
        val shop = web("Laden", "Jungfernstieg 3a, Hamburg", "place")
        val elsewhere = web("Ballindamm 3a")
        val otherTown = OnlineHit(Hit("Jungfernstieg 3a", "Kiel", "address", listOf(54.32, 10.14)), Source.PHOTON)
        val q = "Jungfernstieg 3a"

        val ordered = order(q, local, Web(q, listOf(neighbour, exact, elsewhere, shop)))
        assertEquals(listOf(exact, shop), ordered.top)
        assertEquals(listOf(neighbour, elsewhere), ordered.rest)
        assertEquals(local, ordered.local)
        // Nothing is presented while the web is asked, and without an exact address all stays as it was.
        assertEquals(Ordered(emptyList(), emptyList(), emptyList()), order(q, local, Web(q, busy = true)))
        assertEquals(Ordered(emptyList(), local, listOf(neighbour)), order(q, local, Web(q, listOf(neighbour))))
        assertEquals(Ordered(emptyList(), local, emptyList()), order(q, local, null))
        // A map that has the number needs no rearranging.
        assertTrue(exactOnline(q, local[0].copy(missing = null), listOf(exact)).isEmpty())
        assertTrue(exactOnline(q, local[0], listOf(otherTown)).isEmpty())
    }

    @Test fun onlyTheRoughAreaAndKnownLanguagesGoOut() {
        val url = photonUrl("Burg & Meer", listOf(38.84267, 0.10643), "es")
        assertEquals("https://photon.komoot.io/api?q=Burg+%26+Meer&limit=6&lat=38.8&lon=0.1", url)
        assertTrue(photonUrl("x", null, "de").endsWith("&lang=de"))
        assertTrue(cartoUrl("Calle  Mayor, 3,Villa").endsWith("q=Calle+Mayor+3+Villa"))
    }

    @Test fun houseNumbersWithSuffix() {
        assertEquals(10 to "D", houseNumber("Calle Mayor 10d"))
        assertEquals(10 to "A", houseNumber("Calle Mayor 10 A, Villa"))
        assertEquals(3 to "", houseNumber("Calle 9 de Octubre 3"))
        assertNull(houseNumber("Calle Mayor"))
        assertNull(houseNumber("B12345"))
    }

    @Test fun photonHitsAreCheckedAndNamed() {
        val hits = parsePhoton(PHOTON)
        assertEquals(listOf("Castell de Dénia", "Carrer Major 3"), hits.map { it.name })
        assertEquals(listOf("castle", "address"), hits.map { it.kind })
        assertEquals("Dénia, Spain", hits[0].area)
        for (junk in listOf("", "<html>", "[]", """{"features":"x"}""")) assertTrue(junk, parsePhoton(junk.encodeToByteArray()).isEmpty())
    }

    @Test fun cartoKeepsOnlyTheAskedNumber() {
        val bytes = "[${portal(10, "A")},${portal(10, "", 38.85)},${portal(41, "D")},${portal(10, "D", type = "callejero")}]".encodeToByteArray()
        assertEquals(listOf("Calle de la Prueba 10A"), parseCarto(bytes, 10 to "A", null).map { it.name.replace("10a", "10A") })
        // Den Zusatz D gibt es nicht: 10 und 10 A bleiben zur Wahl, 41 D nicht.
        assertEquals(2, parseCarto(bytes, 10 to "D", null).size)
        assertTrue(parseCarto(bytes, 11 to "", null).isEmpty())
        assertTrue(parseCarto("{}".encodeToByteArray(), 10 to "", null).isEmpty())
    }

    @Test fun cartoOnlyForNumbersInSpain() {
        val asked = mutableListOf<String>()
        fun fetch(url: String): ByteArray {
            asked += url
            return if ("cartociudad" in url) "[${portal(3, "")}]".encodeToByteArray() else PHOTON
        }
        val here = listOf(38.84, 0.1)
        // Nur die Gemeinde geht mit: der Ortsteil davor führte den Dienst an ein anderes Straßenende.
        val local = listOf(Hit("Calle Mayor", "Raval, Villa", "street", here, missing = "3"))
        val hits = online("Calle Mayor 3", here, "de", local, ::fetch)
        assertEquals(Source.CARTO, hits.first().source)
        assertTrue(asked.last().endsWith("Calle+Mayor+3+Villa"))
        asked.clear()
        online("Burg", here, "de", emptyList(), ::fetch)
        online("Hauptstraße 3", listOf(53.55, 9.99), "de", emptyList()) { asked += it; """{"features":[]}""".encodeToByteArray() }
        assertFalse(asked.any { "cartociudad" in it })
    }

    @Test fun streetSectionsAppearOnce() {
        val street = """{"geometry":{"coordinates":[0.1,38.8]},"properties":{"name":"Calle Mayor","type":"street","city":"Villa"}}"""
        val answer = """{"features":[$street,${street.replace("38.8", "38.9")}]}""".encodeToByteArray()
        assertEquals(1, online("Calle Mayor", null, "de", emptyList()) { answer }.size)
    }

    @Test fun noAnswerAtAllIsAnError() {
        assertThrows(IOException::class.java) { online("x y z", null, "de", emptyList()) { throw IOException("weg") } }
        assertTrue(online("Burg", null, "de", emptyList()) { null }.isEmpty())
    }

    @Test fun onlineOnlyWhenTheMapsFallShort() {
        fun hit(name: String, kind: String = "place", missing: String? = null) = Hit(name, "Dénia", kind, listOf(0.0, 0.0), missing = missing)
        assertTrue(needsOnline("x", emptyList()))
        assertTrue(needsOnline("Calle Mayor 10d", listOf(hit("Calle Mayor", "street", "10D"))))
        assertFalse(needsOnline("castell denia", listOf(hit("Castell de Dénia", "castle"))))
        assertFalse(needsOnline("calle campo 3", listOf(hit("Carrer Campo 3", "address"))))
        assertFalse(needsOnline("Strand", listOf(hit("Platja A", "beach"), hit("Platja B", "beach"))))
        assertFalse(needsOnline("38.8426, 0.1064", listOf(hit("38.8426, 0.1064", "coordinate"))))
        // Unscharfe Treffer, die mit der Eingabe nichts zu tun haben.
        assertTrue(needsOnline("Brandenburger Tor", listOf(hit("Torre del Consell", "peak"), hit("Carrer Campo Torres", "street"))))
        // The core says that a word found nothing: ask, whatever the hit looks like.
        assertTrue(needsOnline("Hamburg Rathaus", listOf(hit("Rathaus").copy(partial = true))))
    }

    @Test fun enterNeedsEveryWordOfTheQuery() {
        val prado = Hit("Museo Nacional del Prado", "Madrid, Spain", "museum", listOf(0.0, 0.0))
        assertTrue(covers("Madrid Prado", prado))
        assertFalse(covers("Hamburg Rathaus", Hit("Rathaus", "Dénia", "place", listOf(0.0, 0.0))))
    }
}
