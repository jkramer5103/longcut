package io.github.norobb.longcut

import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Open
import io.github.norobb.longcut.core.Place
import io.github.norobb.longcut.core.PlacesReq
import io.github.norobb.longcut.data.AiHit
import io.github.norobb.longcut.data.AiSources
import io.github.norobb.longcut.data.Understood
import io.github.norobb.longcut.data.isSentence
import io.github.norobb.longcut.data.lookUp
import io.github.norobb.longcut.data.merge
import io.github.norobb.longcut.data.photonTag
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

private val TOWN = listOf(38.827, 0.017)

private fun hit(name: String, north: Double = 0.0, kind: String = "shop", id: String? = null) =
    Hit(name, "Ondara", kind, listOf(TOWN[0] + north, TOWN[1]), id = id)

class AiSearchTest {
    @Test fun aSentenceIsMoreThanAnAddressOrAName() {
        for (q in listOf(
            "Ich möchte eine Fleischerei in Andara suchen", "wo kann ich heute Abend gut Fisch essen in Dénia",
            "Apotheke offen?", "¿farmacia abierta?", "butcher open now nearby", "um 20 Uhr Fisch essen",
        )) assertTrue(q, isSentence(q))
        for (q in listOf(
            "", "Fleischerei", "carnicería Ondara", "Apotheke?", "Calle Marques de Campo 10", "Calle Marques de Campo",
            "Marienstraße 5 in Hamburg Altona", "38.8446, 0.1063", "38° 50' 40\" N 0° 6' 22\" E",
        )) assertFalse(q, isSentence(q))
    }

    @Test fun whatSeveralSourcesKnowLeadsThenTheWordsThenTheKind() {
        val merged = merge(
            text = listOf(AiHit(hit("Carns Pepe", 0.02))),
            category = listOf(AiHit(hit("Carnisseria Sol", 0.001), Open.OPEN), AiHit(hit("Carns Pépe", 0.0205), Open.CLOSED)),
            web = listOf(AiHit(hit("Carnisseria Sol", 0.0011)), AiHit(hit("Far", 0.05)), AiHit(hit("Near", 0.001)), AiHit(hit("Carns Pepe", 0.04))),
            center = TOWN,
        )
        // Pepe: own map and kind. Sol: kind and web. Then the web alone by distance; the second Pepe is another house.
        assertEquals(listOf("Carns Pepe", "Carnisseria Sol", "Near", "Carns Pepe", "Far"), merged.map { it.hit.name })
        assertEquals(listOf(Open.CLOSED, Open.OPEN), merged.take(2).map { it.open })
        assertEquals(20, merge(emptyList(), emptyList(), (1..30).map { AiHit(hit("p$it", it / 100.0)) }, TOWN).size)
    }

    @Test fun theMapLooksAroundTheNamedTown() = runBlocking {
        var asked: PlacesReq? = null
        val tags = mutableListOf<String?>()
        val from = AiSources(
            search = { r ->
                if (r.q == "Ondara") listOf(hit("Ondara", kind = "place"))
                else listOf(hit("Carrer Carnisseria", kind = "street"), hit("Carns Pepe", 0.01, id = "r:1"), hit("Elsewhere", 1.0))
            },
            places = { r -> asked = r; listOf(Place("r:2", "Sol", "shop", at = TOWN, open = Open.OPEN)) },
            place = { _, _, _ -> Place("r:1", at = TOWN, open = Open.CLOSED) },
            title = { it.name },
            photon = { _, _, tag -> tags += tag; listOf(hit("Web", 0.002)) },
        )
        val u = Understood(listOf("carnicería Ondara"), "shop=butcher", "Ondara", true, "")
        val here: LatLon = listOf(38.84, 0.106)
        val found = lookUp(u, here, null, 1_000, { 3600 }, from)
        // The street is not a butcher, the far one is not there, the closed one is out when it has to be open.
        assertEquals(listOf("Web", "Sol"), found.map { it.hit.name })
        assertEquals(PlacesReq(TOWN, "shop=butcher", 1_000, 1_000, 3600, 20), asked)
        assertEquals(listOf<String?>("shop:butcher"), tags)
        // Distances are from where one is, not from the town.
        assertTrue(found.first().hit.distM!! > 5_000)
        assertEquals(listOf("Carns Pepe", "Web", "Sol"), lookUp(u.copy(openNow = false), here, null, 1_000, { 3600 }, from).map { it.hit.name })
    }

    @Test fun categoriesNarrowPhotonWhereOsmHasTheWord() {
        assertEquals(":restaurant", photonTag("restaurant"))
        assertEquals(":bicycle", photonTag("bike_shop"))
        assertEquals("shop:seafood", photonTag("shop=seafood"))
        assertEquals(null, photonTag("station"))
        assertEquals(null, photonTag(""))
    }
}
