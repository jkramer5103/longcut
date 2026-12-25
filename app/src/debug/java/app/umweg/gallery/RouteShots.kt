package app.umweg.gallery

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import app.umweg.core.Err
import app.umweg.core.Fake
import app.umweg.core.Profile
import app.umweg.core.Warn
import app.umweg.data.mapFiles
import app.umweg.map.MapRoute
import app.umweg.map.MapState
import app.umweg.map.Mark
import app.umweg.map.UmwegMap
import app.umweg.ui.Plan
import app.umweg.ui.PlanStatus
import app.umweg.ui.route.PlanActions
import app.umweg.ui.route.PlanContent
import app.umweg.ui.route.rememberReveal

private val routes = listOf("scenic", "balanced", "direct").map(Fake.ROUTES::getValue)
private val round = Fake.ROUTES.getValue("round")
private val ready = Plan(to = Fake.HITS[0], status = PlanStatus.READY, routes = routes)
private val loop = Plan(roundMin = 60, status = PlanStatus.READY, routes = listOf(round, routes[0].copy(kind = round.kind), routes[1].copy(kind = round.kind)))

/** Wie Root: Karte, Zeichnen bis zum Reveal, darüber der Plan. */
@Composable
private fun PlanShot(start: Plan, hasServer: Boolean = false, sunset: Long? = null, expanded: Boolean = false, timeOpen: Boolean = false) {
    val ctx = LocalContext.current
    val files = remember { mapFiles(ctx, Fake.METAS) }
    val map = remember { MapState(listOf(38.8405, 0.1085), 13.6) }
    var plan by remember { mutableStateOf(start) }
    val reveal = rememberReveal(plan)
    Box(Modifier.fillMaxSize()) {
        UmwegMap(
            map, files, Modifier.fillMaxSize(),
            routes = plan.routes.mapIndexed { i, r -> MapRoute(r, i == plan.picked, to = if (i == plan.picked) reveal else Double.MAX_VALUE) },
            marks = plan.route?.let { r -> r.pois.map { Mark(it.at, "poi-${it.kind}", it.name) } + Mark(r.line.last(), "pin", pin = true) }.orEmpty(),
        )
        PlanContent(plan, map, PlanActions(pick = { plan = plan.copy(picked = it) }), Profile.FOOT, hasServer, sunset, expanded, timeOpen)
    }
}

val routeShots: Shots = mapOf(
    "route-ready" to { PlanShot(ready) },
    "route-details" to { PlanShot(ready, expanded = true) },
    "route-late" to {
        PlanShot(ready.copy(arriveBy = System.currentTimeMillis() / 1000 + 1500, routes = listOf(routes[2].copy(warn = listOf(Warn.LATE, Warn.DARK, Warn.STAIRS)))))
    },
    "route-time" to { PlanShot(ready, timeOpen = true) },
    "route-loading" to { PlanShot(Plan(to = Fake.HITS[0], status = PlanStatus.LOADING)) },
    "route-server" to { PlanShot(Plan(to = Fake.HITS[0], status = PlanStatus.LOADING, server = true), hasServer = true) },
    "route-toofar" to { PlanShot(Plan(to = Fake.HITS[6], status = PlanStatus.FAILED, err = Err.TOO_FAR), hasServer = true) },
    "route-noloc" to { PlanShot(Plan(to = Fake.HITS[0], status = PlanStatus.FAILED)) },
    "route-round" to { PlanShot(loop, sunset = System.currentTimeMillis() / 1000 + 1800) },
    "route-round-details" to { PlanShot(loop, sunset = System.currentTimeMillis() / 1000 + 1800, expanded = true) },
    "route-round-loading" to { PlanShot(Plan(roundMin = 30, status = PlanStatus.LOADING)) },
)
