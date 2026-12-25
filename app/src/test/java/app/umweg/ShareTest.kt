package app.umweg

import app.umweg.core.Kind
import app.umweg.core.Profile
import app.umweg.core.Route
import app.umweg.core.RoutePoi
import app.umweg.data.canTrim
import app.umweg.data.decodeLine
import app.umweg.data.encodeLine
import app.umweg.data.gpx
import app.umweg.data.shareLink
import app.umweg.data.trim
import app.umweg.data.visiblePois
import app.umweg.map.meters
import app.umweg.map.running
import java.util.Locale
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ShareTest {
    /** Rund 1,1 km nach Norden. */
    private val line = (0..10).map { listOf(38.84 + it * 0.001, 0.1) }
    private val len = running(line).last()

    @Test fun trimCutsTwoHundredMetres() {
        val t = trim(line, hideStart = true, hideEnd = false)
        assertEquals(200.0, meters(line.first(), t.first()), 1.0)
        assertEquals(line.last()[0], t.last()[0], 1e-9)
        assertEquals(len - 400, running(trim(line, true, true)).last(), 1.0)
        assertEquals(line, trim(line, false, false))
    }

    @Test fun loopHidesBothEnds() {
        val loop = line + line.reversed()
        val t = trim(loop, hideStart = true, hideEnd = false)
        assertTrue(meters(loop.first(), t.first()) > 199)
        assertTrue(meters(loop.last(), t.last()) > 199)
    }

    @Test fun shortRoutesAreNotTrimmed() {
        val short = line.take(3)
        assertFalse(canTrim(short))
        assertEquals(short, trim(short, true, true))
    }

    private fun route(vararg pois: RoutePoi) = Route(Kind.SCENIC, 1.0, len, 0.0, 0.0, 1.0, line, emptyList(), pois = pois.toList())

    @Test fun hiddenPartsKeepNoWaypoints() {
        val r = route(RoutePoi(line[0], 50.0, 0.0, "beach", "Home", 1), RoutePoi(line[5], 550.0, 0.0, "beach", "Middle", 1))
        assertEquals(listOf("Middle"), visiblePois(r, true, false).map { it.name })
        assertEquals(2, visiblePois(r, false, false).size)
    }

    @Test fun gpxIsEscapedXmlWithRootNumbers() {
        val before = Locale.getDefault()
        Locale.setDefault(Locale.GERMANY)
        try {
            val name = "A & <B> \"C\"\u0001"
            val x = gpx(name, line, listOf(RoutePoi(line[1], 1.0, 0.0, "cafe", name, 1)))
            val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(x.byteInputStream())
            assertEquals(line.size, doc.getElementsByTagName("trkpt").length)
            assertEquals("A & <B> \"C\"", doc.getElementsByTagName("name").item(0).textContent)
            assertTrue(x.contains("lat=\"38.840000\" lon=\"0.100000\""))
            assertFalse(x.contains("<time"))
        } finally {
            Locale.setDefault(before)
        }
    }

    @Test fun lineSurvivesEncoding() {
        val l = listOf(listOf(38.84205, -0.10355), listOf(53.5608, 9.983), listOf(-33.9, 151.2))
        val s = encodeLine(l)
        assertTrue(s.all { it.isLetterOrDigit() || it == '-' || it == '_' })
        decodeLine(s)!!.zip(l).forEach { (a, b) -> assertEquals(b[0], a[0], 1e-5); assertEquals(b[1], a[1], 1e-5) }
        assertNull(decodeLine(s.dropLast(1)))
        assertNull(decodeLine("a.b"))
    }

    @Test fun linkKeepsRouteInFragment() {
        val link = shareLink("https://example.org/", Profile.BIKE, line)
        assertEquals("https://example.org/r#1.bike.${encodeLine(line)}", link)
    }
}
