package io.github.norobb.longcut.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import io.github.norobb.longcut.R
import io.github.norobb.longcut.data.canLocate
import io.github.norobb.longcut.map.MapRoute
import io.github.norobb.longcut.map.MapState
import io.github.norobb.longcut.map.Mark
import io.github.norobb.longcut.map.Me
import io.github.norobb.longcut.map.LongcutMap
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.ui.guide.GuideOverlay
import io.github.norobb.longcut.ui.home.HomeOverlay
import io.github.norobb.longcut.ui.place.PlacePage
import io.github.norobb.longcut.ui.place.PlacesOverlay
import io.github.norobb.longcut.ui.place.placeMark
import io.github.norobb.longcut.ui.regions.RegionsPage
import io.github.norobb.longcut.ui.route.PlanOverlay
import io.github.norobb.longcut.ui.route.rememberReveal
import io.github.norobb.longcut.ui.search.SearchPage
import io.github.norobb.longcut.nav.mapCameras
import io.github.norobb.longcut.nav.mapTraffic
import io.github.norobb.longcut.ui.settings.DrivePage
import io.github.norobb.longcut.ui.settings.SettingsPage
import io.github.norobb.longcut.ui.settings.SourcesPage
import io.github.norobb.longcut.ui.walk.ArriveOverlay
import io.github.norobb.longcut.ui.walk.WalkPage
import io.github.norobb.longcut.ui.walk.WalksPage
import io.github.norobb.longcut.ui.welcome.KeysPage
import io.github.norobb.longcut.ui.welcome.WelcomePage
import io.github.norobb.longcut.ui.welcome.WishPage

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

    val places = if (mode == Mode.BROWSE) m.mapPlaces else emptyList()

    AskLocation(m)

    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        LongcutMap(
            map, m.maps, Modifier.fillMaxSize(),
            routes = when (mode) {
                Mode.GUIDE -> listOf(MapRoute(shown!!, true, from = guide?.view?.state?.m ?: 0.0))
                Mode.ARRIVED -> listOf(MapRoute(shown!!, true))
                Mode.PLAN -> plan!!.routes.mapIndexed { i, r -> MapRoute(r, i == plan.picked, to = if (i == plan.picked) reveal else Double.MAX_VALUE) }
                Mode.BROWSE -> emptyList()
            },
            marks = remember(shown, to, places) {
                shown?.pois.orEmpty().map { Mark(it.at, "poi-${it.kind}", it.name) } + listOfNotNull(to?.let { Mark(it.at, "pin", pin = true) }) +
                    places.map(::placeMark)
            },
            me = guide?.let { g -> g.view?.let { v -> Me(if (v.offRoute) g.fix?.at ?: v.at else v.at, g.fix?.acc ?: 0.0, g.heading) } } ?: m.here?.let { Me(it.at, it.acc, it.bearing) },
            onLongPress = { if (mode == Mode.BROWSE || mode == Mode.PLAN) m.goTo(it) },
            onlineMap = m.settings.onlineMap, traffic = guide?.mapTraffic().orEmpty(), cameras = guide?.mapCameras().orEmpty(),
            onMoved = { Guide.following.value = false },
        )
        NavDisplay(m.pages, onBack = m::back, entryProvider = { page ->
            NavEntry(page) {
                when (page) {
                    Page.Home -> AnimatedContent(shownMode, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "Lage") {
                        when (it) {
                            Mode.BROWSE -> if (m.mapPlaces.isEmpty()) HomeOverlay(m, map) else PlacesOverlay(m, map)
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
                    is Page.Place -> PlacePage(m, page.id)
                    Page.Drive -> DrivePage(m)
                    Page.Keys -> KeysPage(m, m::back)
                    Page.Wish -> WishPage(m)
                }
            }
        })
    }
}

/** Vor der ersten Führung: genauen Standort erbitten, und wenn er fehlt, sagen, warum nichts startet. */
@Composable
private fun AskLocation(m: AppModel) {
    val ctx = LocalContext.current
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        if (canLocate(ctx)) {
            m.locationAsk = LocationAsk.NONE
            m.locate(true)
            m.start()
        } else m.locationAsk = LocationAsk.DENIED
    }
    LaunchedEffect(m.locationAsk) {
        if (m.locationAsk == LocationAsk.REQUEST) {
            m.locationAsk = LocationAsk.WAITING
            ask.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
        }
    }
    if (m.locationAsk != LocationAsk.DENIED) return
    AlertDialog(
        onDismissRequest = { m.locationAsk = LocationAsk.NONE },
        text = { Text(stringResource(R.string.guide_needs_location)) },
        confirmButton = {
            TextButton(onClick = {
                m.locationAsk = LocationAsk.NONE
                ctx.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", ctx.packageName, null)))
            }) { Text(stringResource(R.string.home_app_settings)) }
        },
        dismissButton = { TextButton(onClick = { m.locationAsk = LocationAsk.NONE }) { Text(stringResource(R.string.cancel)) } },
    )
}
