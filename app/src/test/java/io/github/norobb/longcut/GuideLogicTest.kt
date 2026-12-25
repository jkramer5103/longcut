package io.github.norobb.longcut

import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.NavEvent
import io.github.norobb.longcut.core.NavState
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.Seg
import io.github.norobb.longcut.core.Turn
import io.github.norobb.longcut.data.Session
import io.github.norobb.longcut.nav.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class GuideLogicTest {
    private val seg = Seg(0, 50, 100.0, 70.0, f = emptyList())
    private val route = Route(Kind.SCENIC, 140.0, 200.0, 0.0, 0.0, 0.5, emptyList(), listOf(seg, seg.copy(i = 1, push = true)))

    @Test fun rerouteIsThrottledAndNeverForRoundTrips() {
        assertTrue(mayReroute(Kind.SCENIC, true, false, 20_000, 5_000))
        assertFalse(mayReroute(Kind.SCENIC, true, false, 19_999, 5_000))
        assertFalse(mayReroute(Kind.SCENIC, true, true, 60_000, 0))
        assertFalse(mayReroute(Kind.SCENIC, false, false, 60_000, 0))
        assertFalse(mayReroute(Kind.ROUND, true, false, 60_000, 0))
    }

    @Test fun announcementsAreOrderedAndArrivalWins() {
        val soon = NavEvent.TurnAhead(1, 1, 100.0)
        val now = NavEvent.TurnAhead(1, 2, 10.0)
        val poi = NavEvent.PoiAhead(0, 50.0)
        assertEquals(listOf(NavEvent.OffRoute, now, soon, poi), ordered(listOf(poi, soon, now, NavEvent.OffRoute)))
        assertEquals(listOf<NavEvent>(NavEvent.Arrived), ordered(listOf(now, NavEvent.Arrived)))
    }

    @Test fun vibrationTellsSidesApart() {
        assertEquals(Buzz.LEFT, buzz(Turn.SHARP_LEFT))
        assertEquals(Buzz.RIGHT, buzz(Turn.SLIGHT_RIGHT))
        assertEquals(Buzz.ALERT, buzz(Turn.STEPS_DOWN))
        assertEquals(Buzz.entries.size, Buzz.entries.map { it.ms.toList() }.toSet().size)
    }

    @Test fun distancesAreRoundedAsSpoken() {
        assertEquals(10, spokenMeters(2.0))
        assertEquals(120, spokenMeters(118.0))
        assertEquals(350, spokenMeters(337.0))
    }

    @Test fun wayBackIsRelativeToHeading() {
        val line = listOf(listOf(0.001, 0.0))
        assertEquals(0.0, wayBack(line, listOf(0.0, 0.0), 0.0), 0.1)
        assertEquals(270.0, wayBack(line, listOf(0.0, 0.0), 90.0), 0.1)
    }

    @Test fun sessionExpiresSixHoursAfterTheLastFix() {
        val h = 3_600_000L
        val s = Session(route, Profile.FOOT, null, NavState(lastT = 10 * h), started = h)
        assertFalse(expired(s, 15 * h))
        assertTrue(expired(s, 17 * h))
        assertTrue(expired(s.copy(state = null), 8 * h))
    }

    @Test fun newRouteKeepsWhatWasWalked() {
        val c = carried(NavState(m = 500.0, walkedM = 800.0, saidStep = 4, offSince = 1, started = 7))!!
        assertEquals(NavState(walkedM = 800.0, started = 7), c)
        assertNull(carried(null))
    }

    @Test fun currentSegmentFollowsTheMeters() {
        assertFalse(segAt(route, 50.0)!!.push)
        assertTrue(segAt(route, 150.0)!!.push)
        assertTrue(segAt(route, 999.0)!!.push)
    }
}
