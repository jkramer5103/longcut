package io.github.norobb.longcut

import io.github.norobb.longcut.ui.walk.highlights
import io.github.norobb.longcut.nav.passed
import io.github.norobb.longcut.core.RoutePoi
import io.github.norobb.longcut.data.Walk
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
        assertTrue(tooLong(39 * 60.0, 20 * 60.0))
        assertFalse(tooLong(22 * 60.0, 20 * 60.0))
        assertFalse(tooLong(39 * 60.0, null))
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
        val c = carried(NavState(m = 500.0, markM = 490.0, peakM = 510.0, walkedM = 800.0, saidStep = 4, offSince = 1, started = 7))!!
        assertEquals(NavState(walkedM = 800.0, started = 7), c)
        assertNull(carried(null))
    }

    @Test fun currentSegmentFollowsTheMeters() {
        assertFalse(segAt(route, 50.0)!!.push)
        assertTrue(segAt(route, 150.0)!!.push)
        assertTrue(segAt(route, 999.0)!!.push)
    }

    @Test fun gpsJumpsAreNotWalked() {
        fun state(walked: Double, t: Long) = NavState(walkedM = walked, markT = t)
        // 2 km in einer Minute Funkloch geht zu Fuß nicht.
        assertEquals(2000.0, jumped(Profile.FOOT, state(500.0, 0), state(2500.0, 60_000), null), 0.0)
        assertEquals(0.0, jumped(Profile.FOOT, state(500.0, 0), state(580.0, 60_000), null), 0.0)
        // Im Auto durch den Tunnel schon, und auf der Fähre sagt das GPS selbst, wie schnell es geht.
        assertEquals(0.0, jumped(Profile.CAR, state(500.0, 0), state(2500.0, 60_000), null), 0.0)
        assertEquals(0.0, jumped(Profile.FOOT, state(0.0, 0), state(400.0, 30_000), 12.0), 0.0)
        assertEquals(0.0, jumped(Profile.FOOT, null, state(0.0, 5_000), null), 0.0)
    }

    @Test fun rerouteKeepsTheWayAlreadyWalked() {
        fun line(from: Int, to: Int) = (from..to).map { listOf(38.0 + it * 0.001, 0.0) }
        val step = 111.195
        fun part(from: Int, to: Int) = Route(
            Kind.SCENIC, (to - from) * 80.0, (to - from) * step, 0.0, 0.0, 40.0, line(from, to),
            listOf(Seg(0, 40, (to - from) * step, (to - from) * 80.0, f = emptyList())),
        )
        val walked = head(part(0, 4), 2.5 * step)
        assertEquals(2.5 * step, walked.lenM, 0.5)
        assertEquals(200.0, walked.durS, 0.5)
        assertEquals(38.0025, walked.line.last()[0], 1e-6)
        val all = joined(walked, part(10, 12))
        assertEquals(4.5 * step, all.lenM, 0.5)
        assertEquals(360.0, all.durS, 0.5)
        assertEquals(walked.line.size, all.segs.last().i)
        assertEquals(all.lenM, all.segs.sumOf { it.lenM }, 0.5)
        assertEquals(part(0, 1), joined(null, part(0, 1)))
    }

    @Test fun onlyWhatLiesBehindCountsAsPassed() {
        val done = route.copy(lenM = 100.0)
        val s = Session(route, Profile.FOOT, null, NavState(m = 40.0, peakM = 50.0, walkedM = 900.0), 0, done = done)
        // Detours add to what was walked, not to what was passed.
        assertEquals(150.0, passed(s), 0.0)
        assertEquals(0.0, passed(s.copy(state = null, done = null)), 0.0)
        fun poi(m: Double) = RoutePoi(listOf(0.0, 0.0), m, 0.0, "castle", "p$m", 1)
        val walk = Walk(0, 0, Profile.FOOT, "x", route.copy(pois = listOf(poi(120.0), poi(400.0))), 900.0, false, passedM = passed(s))
        assertEquals(listOf("p120.0"), walk.highlights(3).map { it.name })
        assertEquals(2, walk.copy(arrived = true).highlights(3).size)
    }
}
