package io.github.norobb.longcut

import io.github.norobb.longcut.data.Review
import io.github.norobb.longcut.data.parseCommons
import io.github.norobb.longcut.data.parseReviews
import io.github.norobb.longcut.data.stars
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

private fun page(mime: String, host: String) =
    """{"imageinfo":[{"mime":"$mime","thumburl":"https://$host/a.jpg","descriptionurl":"https://commons.wikimedia.org/wiki/File:A.jpg",
    "extmetadata":{"Artist":{"value":"<a href=\"x\">Ana &amp; Bo</a>"},"LicenseShortName":{"value":"CC BY-SA 4.0"}}}]}"""

class MediaTest {
    @Test fun onlyJpegsFromWikimediaWithCredit() {
        val bytes = """{"query":{"pages":[${page("image/jpeg", "thumb.wikimedia.org")},${page("image/png", "upload.wikimedia.org")},${page("image/jpeg", "evil.example")},${page("image/jpeg", "wikimedia.org.evil.example")},{}]}}""".encodeToByteArray()
        val photo = parseCommons(bytes).single()
        assertEquals("Ana & Bo", photo.author)
        assertEquals("CC BY-SA 4.0", photo.license)
        assertTrue(parseCommons("""{"batchcomplete":true}""".encodeToByteArray()).isEmpty())
        assertTrue(parseCommons("<html>".encodeToByteArray()).isEmpty())
        assertThrows(java.io.IOException::class.java) { parseCommons("""{"error":{"code":"cirrussearch-too-busy-error"}}""".encodeToByteArray()) }
    }

    @Test fun photosThatNameThePlaceComeFirstAndMuseumPiecesGo() {
        fun p(index: Int, title: String, categories: String = "") = """{"index":$index,"title":"File:$title.jpg","imageinfo":[{"mime":"image/jpeg",
            "thumburl":"https://thumb.wikimedia.org/$index.jpg","descriptionurl":"https://commons.wikimedia.org/$index",
            "extmetadata":{"Categories":{"value":"$categories"}}}]}"""
        val bytes = """{"query":{"pages":[${p(3, "Tower", "Castell de Dénia")},${p(1, "Street near the port")},${p(0, "Plate", "18th-century pottery in Spain")},
            ${p(2, "Lunch at El Convent")},${p(4, "Plaça del Convent")}]}}""".encodeToByteArray()
        val castle = parseCommons(bytes, "Castell de Dénia")
        assertEquals(listOf("3", "1", "2", "4"), castle.map { it.page.substringAfterLast('/') })
        assertEquals(listOf(true, false, false, false), castle.map { it.match })
        assertEquals("2", parseCommons(bytes, "El Convent").first { it.match }.page.substringAfterLast('/'))
        assertEquals(1, parseCommons(bytes, "El Convent").count { it.match })
        // Without a name nothing matches, and the order is by distance.
        assertTrue(parseCommons(bytes).none { it.match })
    }

    @Test fun reviewsOfTheNeighbourStayOut() {
        fun r(name: String, rating: String, text: String) = """{"payload":{"sub":"geo:38.8,0.1?q=$name&u=30","rating":$rating,"opinion":"$text"}}"""
        val bytes = """{"reviews":[${r("Castell%20de%20D%C3%A9nia", "80", "schön")},${r("Bar Pepe", "20", "nein")},${r("castell de denia", "60", "")},${r("Castell de Dénia", "700", "")}]}""".encodeToByteArray()
        val list = parseReviews(bytes, "Castell de Dénia")
        assertEquals(listOf(Review(80, "schön"), Review(60, "")), list)
        assertEquals(3.5, stars(list)!!, 1e-9)
        assertNull(stars(listOf(Review(null, "x"))))
        assertTrue(parseReviews("{}".encodeToByteArray(), "x").isEmpty())
    }
}
