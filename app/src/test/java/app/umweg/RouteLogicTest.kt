package app.umweg

import app.umweg.core.Kind
import app.umweg.core.Route
import app.umweg.core.Seg
import app.umweg.ui.route.beautyShares
import app.umweg.ui.route.extraMinutes
import app.umweg.ui.route.fitLine
import app.umweg.ui.route.nextAt
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RouteLogicTest {
    @Test fun pastTimeMeansTomorrow() {
        val noon = 12 * 3600L
        assertEquals(13 * 3600L, nextAt(noon, 13, 0, ZoneOffset.UTC))
        assertEquals(86_400 + 11 * 3600L, nextAt(noon, 11, 0, ZoneOffset.UTC))
        assertEquals(86_400 + noon, nextAt(noon, 12, 0, ZoneOffset.UTC))
    }

    private fun route(kind: Kind, s: Double) = Route(kind, s, 0.0, 0.0, 0.0, 0.0, emptyList(), emptyList())

    @Test fun extraMatchesShownMinutes() {
        val direct = route(Kind.DIRECT, 1593.0) // 27 min
        val scenic = route(Kind.SCENIC, 2171.0) // 36 min
        assertEquals(9, extraMinutes(scenic, listOf(scenic, direct)))
        assertNull(extraMinutes(direct, listOf(scenic, direct)))
        assertNull(extraMinutes(scenic, listOf(scenic)))
    }

    @Test fun sharesAddUp() {
        val segs = listOf(20, 38, 64, 65, 98).map { Seg(0, it, 10.0, 1.0, f = emptyList()) }
        assertEquals(Triple(20.0, 20.0, 10.0), beautyShares(segs))
    }

    @Test fun lineKeepsAspectAndStaysInside() {
        val p = fitLine(listOf(listOf(0.0, 0.0), listOf(1.0, 0.0)), 100f, 50f)
        assertEquals(50f to 50f, p[0])
        assertEquals(50f to 0f, p[1])
        assertEquals(listOf(50f to 25f), fitLine(listOf(listOf(1.0, 1.0)), 100f, 50f))
    }
}
