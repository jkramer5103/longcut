package io.github.norobb.longcut.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import io.github.norobb.longcut.map.MapRoute
import io.github.norobb.longcut.map.MapState
import io.github.norobb.longcut.map.Mark
import io.github.norobb.longcut.map.Me
import io.github.norobb.longcut.map.LongcutMap
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.ui.guide.GuideOverlay
import io.github.norobb.longcut.ui.home.HomeOverlay
import io.github.norobb.longcut.ui.regions.RegionsPage
import io.github.norobb.longcut.ui.route.PlanOverlay
import io.github.norobb.longcut.ui.route.rememberReveal
import io.github.norobb.longcut.ui.search.SearchPage
import io.github.norobb.longcut.ui.settings.SettingsPage
import io.github.norobb.longcut.ui.settings.SourcesPage
import io.github.norobb.longcut.ui.walk.ArriveOverlay
import io.github.norobb.longcut.ui.walk.WalkPage
import io.github.norobb.longcut.ui.walk.WalksPage
import io.github.norobb.longcut.ui.welcome.WelcomePage

private enum class Mode { BROWSE, PLAN, GUIDE, ARRIVED }

/** Karte unten, darüber die Bedienung der jeweiligen Lage und bei Bedarf eine ganze Seite. */
@Composable
fun Root(m: AppModel) {
    if (!m.settings.welcomed) return WelcomePage(m)
    val map = remember { MapState(listOf(38.8409, 0.1059), 12.0) }
    val guide by Guide.state.collectAsState()
    val finished by Guide.finished.collectAsState()
    val plan = m.plan
    val mode = when {
        guide != null -> Mode.GUIDE
        finished != null -> Mode.ARRIVED
        plan != null -> Mode.PLAN
        else -> Mode.BROWSE
    }
    // NavDisplay behält den Inhalt einer Seite; ohne State sähe er immer die alte Lage.
    val shownMode by rememberUpdatedState(mode)
    val reveal = rememberReveal(plan)
    val shown = guide?.session?.route ?: finished?.route ?: plan?.route
    val to = guide?.session?.to ?: plan?.to

    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        LongcutMap(
            map, m.maps, Modifier.fillMaxSize(),
            routes = when (mode) {
                Mode.GUIDE -> listOf(MapRoute(shown!!, true, from = guide?.view?.state?.m ?: 0.0))
                Mode.ARRIVED -> listOf(MapRoute(shown!!, true))
                Mode.PLAN -> plan!!.routes.mapIndexed { i, r -> MapRoute(r, i == plan.picked, to = if (i == plan.picked) reveal else Double.MAX_VALUE) }
                Mode.BROWSE -> emptyList()
            },
            marks = remember(shown, to) {
                shown?.pois.orEmpty().map { Mark(it.at, "poi-${it.kind}", it.name) } + listOfNotNull(to?.let { Mark(it.at, "pin", pin = true) })
            },
            me = guide?.let { g -> g.view?.let { v -> Me(if (v.offRoute) g.fix?.at ?: v.at else v.at, g.fix?.acc ?: 0.0, g.heading) } } ?: m.here?.let { Me(it.at, it.acc, it.bearing) },
            onLongPress = { if (mode == Mode.BROWSE || mode == Mode.PLAN) m.goTo(it) },
            onMoved = { Guide.following.value = false },
        )
        NavDisplay(m.pages, onBack = m::back, entryProvider = { page ->
            NavEntry(page) {
                when (page) {
                    Page.Home -> AnimatedContent(shownMode, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "Lage") {
                        when (it) {
                            Mode.BROWSE -> HomeOverlay(m, map)
                            Mode.PLAN -> PlanOverlay(m, map)
                            Mode.GUIDE -> GuideOverlay(m, map)
                            Mode.ARRIVED -> ArriveOverlay(m, map)
                        }
                    }
                    is Page.Search -> SearchPage(m, page.start)
                    Page.Walks -> WalksPage(m)
                    is Page.WalkDetail -> WalkPage(m, page.id)
                    Page.Regions -> RegionsPage(m)
                    Page.Settings -> SettingsPage(m)
                    Page.Sources -> SourcesPage(m)
                }
            }
        })
    }
}
