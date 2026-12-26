package io.github.norobb.longcut

import com.sun.net.httpserver.HttpServer
import io.github.norobb.longcut.data.MapRequest
import io.github.norobb.longcut.data.RegionInfo
import io.github.norobb.longcut.data.body
import io.github.norobb.longcut.data.has
import io.github.norobb.longcut.data.openRequests
import io.github.norobb.longcut.data.placeRequest
import io.github.norobb.longcut.data.postMapRequest
import io.github.norobb.longcut.data.townRequest
import java.net.InetSocketAddress
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MapRequestTest {
    @Test fun aPlaceIsRoundedAndATownTrimmed() {
        assertEquals("""{"at":[64.15,-21.94]}""", placeRequest(listOf(64.14612, -21.94261)).body())
        assertEquals("""{"at":[0.0,-33.87]}""", placeRequest(listOf(-0.001, -33.8688)).body())
        assertEquals("{\"q\":\"Vik \\\"south\\\", Iceland\"}", townRequest("  Vik \"south\", Iceland \n")!!.body())
        assertEquals("Vik", townRequest("V\u200Bik\u00AD")!!.q)
        assertNull(townRequest(" a "))
        assertEquals(80, townRequest("x".repeat(200))!!.q!!.length)
    }

    @Test fun theSameMapIsNotAskedTwiceWithinADay() {
        val day = 24 * 60 * 60 * 1000L
        val place = placeRequest(listOf(64.14612, -21.94261)).copy(time = 1_000)
        val town = MapRequest(q = "Vik, Iceland", time = 1_000)
        val both = listOf(place, town)
        assertEquals(both, openRequests(both, 1_000 + day - 1, emptyList()))
        assertTrue(openRequests(both, 1_000 + day, emptyList()).isEmpty())
        // The catalogue has the place now; nothing says where the town is.
        val iceland = RegionInfo(id = "iceland", bbox = listOf(63.0, -25.0, 67.0, -13.0))
        assertEquals(listOf(town), openRequests(both, 2_000, listOf(iceland)))
        assertTrue(both.has(placeRequest(listOf(64.151, -21.939))))
        assertTrue(both.has(townRequest("vik, iceland")!!))
        assertFalse(both.has(townRequest("Vik, Norway")!!))
        assertFalse(both.has(placeRequest(listOf(64.2, -21.94))))
    }

    @Test fun onlyTheBodyIsPosted() {
        var sent = ""
        var title: String? = "unset"
        var status = 200
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/topic") { x ->
            title = x.requestHeaders.getFirst("Title")
            sent = x.requestMethod + " " + x.requestBody.readBytes().decodeToString()
            x.sendResponseHeaders(status, -1)
            x.close()
        }
        server.start()
        val url = "http://127.0.0.1:${server.address.port}/topic"
        try {
            assertTrue(postMapRequest(MapRequest(q = "Vik, Iceland", time = 5), url))
            assertEquals("""POST {"q":"Vik, Iceland"}""", sent)
            assertNull(title)
            status = 429
            assertFalse(postMapRequest(MapRequest(q = "Vik"), url))
        } finally {
            server.stop(0)
        }
        assertFalse(postMapRequest(MapRequest(q = "Vik"), url))
    }
}
