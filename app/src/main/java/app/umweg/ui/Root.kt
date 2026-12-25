package app.umweg.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import app.umweg.map.Mark
import app.umweg.map.MapRoute
import app.umweg.map.MapState
import app.umweg.map.Me
import app.umweg.map.UmwegMap
import app.umweg.nav.Guide

/** Karte unten, darüber die Bedienung der jeweiligen Lage und bei Bedarf eine ganze Seite. */
@Composable
fun Root(m: AppModel) {
    val map = remember { MapState(listOf(38.8409, 0.1059), 12.0) }
    val guide by Guide.state.collectAsState()
    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        val plan = m.plan
        UmwegMap(
            map, m.maps, Modifier.fillMaxSize(),
            routes = plan?.routes.orEmpty().mapIndexed { i, r -> MapRoute(r, i == plan?.picked) },
            marks = plan?.route?.pois.orEmpty().map { Mark(it.at, "poi-${it.kind}", it.name) } + listOfNotNull(plan?.to?.let { Mark(it.at, "pin", pin = true) }),
            me = m.here?.let { Me(it.at, it.acc, it.bearing) },
        )
        NavDisplay(m.pages, onBack = m::back, entryProvider = { page -> NavEntry(page) { Text(page.toString()) } })
    }
}
