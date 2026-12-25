package io.github.norobb.longcut.ui.search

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
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.SearchReq
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.Page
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

    suspend fun search(q: String) = try {
        Found(q, m.core.search(SearchReq(q, m.here?.at)))
    } catch (e: CoreError) {
        Found(q, err = e.err)
    }
    // Jede Eingabe bricht die vorige Suche ab, es zählt also nur die neueste.
    LaunchedEffect(q, attempt) {
        if (q.isBlank()) found = null else { delay(150); found = search(q) }
    }

    fun pick(hit: Hit?) {
        if (!start) m.goTo(hit!!) else {
            hit?.let(m.store::remember)
            m.startFrom(hit)
        }
    }

    SearchContent(
        field, found, recents, start, m.regions?.isEmpty() == true,
        SearchActions(
            back = m::back,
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
