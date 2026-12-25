package app.umweg.gallery

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import app.umweg.core.Fake
import app.umweg.core.Fix
import app.umweg.core.NavState
import app.umweg.core.NavView
import app.umweg.core.Profile
import app.umweg.data.Session
import app.umweg.map.MapState
import app.umweg.map.Me
import app.umweg.map.pointAt
import app.umweg.map.running
import app.umweg.nav.GuideState
import app.umweg.nav.heading
import app.umweg.ui.guide.FollowCamera
import app.umweg.ui.guide.GuideContent

/** Führung `m` Meter nach dem Start der schönsten Beispielroute. */
@Composable
private fun Guided(
    m: Double,
    kind: String = "scenic",
    off: Boolean = false,
    waiting: Boolean = false,
    following: Boolean = true,
    armed: Boolean = false,
    profile: Profile = Profile.FOOT,
    change: (GuideState) -> GuideState = { it },
) {
    val route = Fake.ROUTES.getValue(kind)
    val at = running(route.line)
    val on = pointAt(route.line, at, m)
    val look = heading(on, pointAt(route.line, at, m + 25))
    val here = if (off) listOf(on[0] + 0.0005, on[1] + 0.0004) else on
    val step = route.steps.indexOfFirst { it.m > m }.let { if (it < 0) route.steps.lastIndex else it }
    val left = route.lenM - m
    val view = NavView(on, look, off, if (off) 64.0 else 0.0, step, route.steps[step].m - m, left, left / 1.3, state = NavState(m = m))
    val s = change(GuideState(Session(route, profile, Fake.HITS[0], null, 0), view.takeUnless { waiting }, fix = Fix(here, 8.0, 0), heading = look))
    val map = remember { MapState(on, 16.0) }
    var inset by remember { mutableStateOf<List<Int>?>(null) }
    MapBackdrop(listOf(route), from = m, me = Me(here, 8.0, look), state = map) {
        FollowCamera(map, s, following, inset)
        // Feste Uhrzeit, damit die Bilder vergleichbar bleiben.
        GuideContent(s, following, {}, {}, {}, { inset = it }, now = 1_766_660_000_000, armed = armed)
    }
}

val guideShots: Shots = mapOf(
    "guide-wait" to { Guided(0.0, waiting = true) },
    "guide-straight" to { Guided(420.0) },
    "guide-soon" to { Guided(640.0) },
    "guide-now" to { Guided(690.0) },
    "guide-then" to { Guided(860.0) },
    "guide-poi" to { Guided(830.0, following = false) },
    "guide-push" to { Guided(1050.0, profile = Profile.BIKE) { s -> s.copy(session = s.session.copy(route = s.session.route.copy(segs = s.session.route.segs.map { it.copy(push = true) }))) } },
    "guide-off" to { Guided(1180.0, off = true) },
    "guide-reroute" to { Guided(1180.0, off = true) { it.copy(rerouting = true) } },
    "guide-weak" to { Guided(1500.0) { it.copy(weakGps = true, voice = false) } },
    "guide-end" to { Guided(1500.0, armed = true) },
)
