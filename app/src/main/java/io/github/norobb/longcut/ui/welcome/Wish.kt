package io.github.norobb.longcut.ui.welcome

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.SearchReq
import io.github.norobb.longcut.data.AiError
import io.github.norobb.longcut.data.AiException
import io.github.norobb.longcut.data.Wish
import io.github.norobb.longcut.data.wish
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.Page
import io.github.norobb.longcut.ui.Sign
import io.github.norobb.longcut.ui.label
import io.github.norobb.longcut.ui.settings.ListPage
import io.github.norobb.longcut.ui.sign.PlainButton
import io.github.norobb.longcut.ui.sign.Plate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Was sich aus einem Wunsch planen lässt. */
enum class Goal { PLACE, ROUND, NOTHING }

val Wish.goal get() = when {
    destination != null -> Goal.PLACE
    minutes != null -> Goal.ROUND
    else -> Goal.NOTHING
}

sealed interface WishState {
    data object Idle : WishState
    data object Busy : WishState
    data class Failed(val error: AiError) : WishState
    /** `place` = Treffer der Offline-Suche zum genannten Ziel, null = nichts gefunden. */
    data class Ready(val wish: Wish, val place: Hit?) : WishState
}

@Composable
fun WishPage(m: AppModel) {
    var words by rememberSaveable { mutableStateOf("") }
    var state by remember { mutableStateOf<WishState>(WishState.Idle) }
    val scope = rememberCoroutineScope()
    WishContent(
        words, state, service = m.ai?.takeIf { it.model.isNotBlank() }?.let { a -> Service.entries.first { it.holds(a) } },
        onWords = { words = it; state = WishState.Idle },
        onSend = {
            val account = m.ai ?: return@WishContent
            state = WishState.Busy
            scope.launch {
                state = try {
                    val w = withContext(Dispatchers.IO) { wish(account, words) }
                    val place = w.destination?.let {
                        try { m.core.search(SearchReq(it, m.here?.at, 1)).firstOrNull() } catch (_: CoreError) { null }
                    }
                    WishState.Ready(w, place)
                } catch (e: AiException) {
                    WishState.Failed(e.error)
                }
            }
        },
        onConfirm = confirm@{
            val ready = state as? WishState.Ready ?: return@confirm
            val w = ready.wish
            w.profile?.let { p -> m.update { it.copy(profile = p) } }
            when {
                ready.place != null -> m.goTo(ready.place, w.minutes, w.likes)
                w.goal == Goal.ROUND -> {
                    m.pages.retainAll { it == Page.Home }
                    m.roundTrip(w.minutes!!, w.likes)
                }
            }
        },
        onSearch = { m.searchText = (state as? WishState.Ready)?.wish?.destination; m.open(Page.Search()) },
        onKeys = { m.open(Page.Keys) },
        onBack = m::back,
    )
}

@Composable
fun WishContent(
    words: String,
    state: WishState,
    /** Null = kein Konto mit Modell. */
    service: Service?,
    onWords: (String) -> Unit = {},
    onSend: () -> Unit = {},
    onConfirm: () -> Unit = {},
    onSearch: () -> Unit = {},
    onKeys: () -> Unit = {},
    onBack: () -> Unit = {},
) {
    ListPage(stringResource(R.string.ai_wish_title), onBack) {
        item {
            Column(Modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (service == null) {
                    Text(stringResource(R.string.ai_wish_no_key), style = MaterialTheme.typography.bodyLarge)
                    PlainButton(onKeys, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ai_setup)) }
                    return@Column
                }
                OutlinedTextField(
                    words, { if (it.length <= 500) onWords(it) }, Modifier.fillMaxWidth(),
                    label = { Text(stringResource(R.string.ai_wish_label)) },
                    placeholder = { Text(stringResource(R.string.ai_wish_example)) },
                    minLines = 3,
                )
                Text(stringResource(R.string.ai_wish_sends, stringResource(service.title)), style = MaterialTheme.typography.bodyMedium, color = Sign.post)
                PlainButton(onSend, Modifier.fillMaxWidth(), enabled = words.isNotBlank() && state != WishState.Busy) { Text(stringResource(R.string.ai_wish_send)) }
                Column(Modifier.semantics { liveRegion = LiveRegionMode.Polite }, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    when (state) {
                        WishState.Idle -> Unit
                        WishState.Busy -> Text(stringResource(R.string.ai_waiting), style = MaterialTheme.typography.titleMedium)
                        is WishState.Failed -> Text(stringResource(state.error.text), color = Sign.rowan, style = MaterialTheme.typography.titleMedium)
                        is WishState.Ready -> Preview(state, onConfirm, onSearch)
                    }
                }
            }
        }
    }
}

@Composable
private fun Preview(s: WishState.Ready, onConfirm: () -> Unit, onSearch: () -> Unit) {
    val w = s.wish
    val unsaid = stringResource(R.string.ai_wish_unsaid)
    Text(stringResource(R.string.ai_wish_understood), style = MaterialTheme.typography.titleLarge)
    Fact(R.string.ai_wish_mode, w.profile?.let { stringResource(it.label) } ?: unsaid)
    Fact(R.string.ai_wish_time, w.minutes?.let { stringResource(R.string.ai_wish_minutes, it) } ?: unsaid)
    Fact(R.string.ai_wish_to, w.destination ?: unsaid)
    val likes = w.likes.map { stringResource(it.label) }
    Fact(R.string.ai_wish_likes, likes.joinToString("\n").ifEmpty { unsaid })
    when {
        w.goal == Goal.NOTHING -> Text(stringResource(R.string.ai_wish_nothing), style = MaterialTheme.typography.bodyLarge)
        w.goal == Goal.PLACE && s.place == null -> {
            Text(stringResource(R.string.ai_wish_not_found), style = MaterialTheme.typography.bodyLarge)
            PlainButton(onSearch, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ai_wish_search)) }
        }
        else -> {
            s.place?.let { Fact(R.string.ai_wish_found, listOf(it.name, it.area).filter(String::isNotEmpty).joinToString(", ")) }
            Plate(Modifier.fillMaxWidth(), onClick = onConfirm) {
                Text(stringResource(if (w.goal == Goal.ROUND) R.string.ai_wish_round else R.string.ai_wish_go), Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun Fact(label: Int, value: String) = Row(Modifier.semantics(mergeDescendants = true) {}) {
    Column {
        Text(stringResource(label), style = MaterialTheme.typography.labelMedium, color = Sign.post)
        Text(value, style = MaterialTheme.typography.titleMedium)
    }
}

/** Beschreibung erst auf Tipp. Die Antwort ist fremder Text und wird nur angezeigt. */
@Composable
internal fun DescribeWay(route: Route, describe: suspend (Route) -> String) {
    var text by remember(route) { mutableStateOf<String?>(null) }
    var error by remember(route) { mutableStateOf<AiError?>(null) }
    var busy by remember(route) { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (text == null) {
            PlainButton(
                {
                    busy = true
                    error = null
                    scope.launch {
                        try { text = describe(route) } catch (e: AiException) { error = e.error }
                        busy = false
                    }
                },
                Modifier.fillMaxWidth(), enabled = !busy,
            ) { Text(stringResource(if (busy) R.string.ai_waiting else R.string.ai_describe)) }
            Text(stringResource(R.string.ai_describe_sends), style = MaterialTheme.typography.bodySmall, color = Sign.post)
        }
        Column(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
            text?.let {
                Text(it, style = MaterialTheme.typography.bodyLarge)
                Text(stringResource(R.string.ai_describe_from), style = MaterialTheme.typography.bodySmall, color = Sign.post)
            }
            error?.let { Text(stringResource(it.text), color = Sign.rowan, style = MaterialTheme.typography.titleMedium) }
        }
    }
}
