package io.github.norobb.longcut.ui.search

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalResources
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.SearchReq
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.Page
import io.github.norobb.longcut.ui.place.Nearby
import io.github.norobb.longcut.ui.place.NearbyResult
import io.github.norobb.longcut.ui.place.hit
import io.github.norobb.longcut.ui.place.nearby
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** `start` = es wird der Startpunkt gewählt, sonst das Ziel. */
@Composable
fun SearchPage(m: AppModel, start: Boolean) {
    val field = rememberTextFieldState()
    LaunchedEffect(m.searchText) { m.searchText?.let { field.setTextAndPlaceCursorAtEnd(it); m.searchText = null } }
    val q = field.text.toString()
    var found by remember { mutableStateOf<Found?>(null) }
    var attempt by remember { mutableIntStateOf(0) }
    var recents by remember { mutableStateOf(m.store.recents()) }
    val scope = rememberCoroutineScope()
    val res = LocalResources.current

    suspend fun search(q: String) = try {
        Found(q, m.core.search(SearchReq(q, m.here?.at)))
    } catch (e: CoreError) {
        Found(q, err = e.err)
    }
    // Jede Eingabe bricht die vorige Suche ab, es zählt also nur die neueste.
    LaunchedEffect(q, attempt) {
        if (q.isBlank()) found = null else { delay(150); found = search(q) }
    }

    // Die nächsten Orte zur gewählten Art; `null` = lädt noch.
    val category = m.category
    var near by remember(category, m.openNow) { mutableStateOf<NearbyResult?>(null) }
    val here = m.here?.at
    // Erst ab etwa 100 m Bewegung neu fragen, nicht bei jedem Messwert.
    val spot = here?.map { (it * 1000).roundToInt() }
    LaunchedEffect(category, m.openNow, spot, attempt) {
        if (category == null || here == null) return@LaunchedEffect
        near = try {
            NearbyResult(nearby(m.core, category, here, m.openNow, System.currentTimeMillis() / 1000, m.zone(here)))
        } catch (e: CoreError) {
            NearbyResult(err = e.err)
        }
    }
    BackHandler(category != null) { m.category = null }

    fun pick(hit: Hit?) {
        if (!start && hit?.id != null) m.open(Page.Place(hit.id))
        else if (!start) m.goTo(hit!!) else {
            hit?.let { m.store.remember(it.copy(id = null)) }
            m.startFrom(hit)
        }
    }

    SearchContent(
        field, found, recents, start, m.regions?.isEmpty() == true,
        nearby = category?.let { Nearby(it, m.openNow, here != null, near) },
        on = SearchActions(
            back = { if (m.category != null) m.category = null else m.back() },
            category = { field.clearText(); m.category = it },
            openNow = { m.openNow = it },
            place = { p -> if (start) pick(p.hit(res)) else m.open(Page.Place(p.id)) },
            onMap = { m.mapPlaces = it; while (m.pages.size > 1) m.back() },
            pick = ::pick,
            enter = {
                if (q.isNotBlank()) scope.launch {
                    (found?.takeIf { it.q == q } ?: search(q).also { found = it }).hits.firstOrNull()?.let(::pick)
                }
            },
            retry = { found = null; attempt++ },
            clearRecents = { m.store.clearRecents(); recents = emptyList() },
            regions = { m.open(Page.Regions) },
        ),
    )
}
