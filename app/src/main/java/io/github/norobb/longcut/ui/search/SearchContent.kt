package io.github.norobb.longcut.ui.search

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearWavyProgressIndicator
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedListItem
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Err
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.ui.placeIcon
import io.github.norobb.longcut.ui.text

/** Das Ergebnis zur Anfrage [q]; bei einem Fehler sind die Treffer leer. */
data class Found(val q: String, val hits: List<Hit> = emptyList(), val err: Err? = null)

class SearchActions(
    val back: () -> Unit = {},
    /** Null = „Mein Standort“, nur beim Startpunkt. */
    val pick: (Hit?) -> Unit = {},
    val enter: () -> Unit = {},
    val retry: () -> Unit = {},
    val clearRecents: () -> Unit = {},
    val regions: () -> Unit = {},
)

/** Beschriftung und zugleich Suchwort; jedes steht in `KINDS` in core/src/search.rs. */
private val CATEGORIES = listOf(
    R.string.search_cat_beach to "beach",
    R.string.search_cat_viewpoint to "viewpoint",
    R.string.search_cat_park to "park",
    R.string.search_cat_cafe to "cafe",
    R.string.search_cat_station to "station",
    R.string.search_cat_water to "drinking_water",
    R.string.search_cat_toilets to "toilets",
)

@Composable
fun SearchContent(
    field: TextFieldState,
    found: Found?,
    recents: List<Hit>,
    start: Boolean,
    noRegion: Boolean,
    on: SearchActions,
) {
    val q = field.text.toString()
    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surfaceContainer) {
        Column(
            Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Top)).imePadding(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Field(field, start, on)
            Box(Modifier.widthIn(max = 600.dp).fillMaxWidth().heightIn(min = 12.dp).padding(horizontal = 24.dp), Alignment.Center) {
                // Alte Treffer bleiben stehen, während die neue Anfrage läuft.
                if (q.isNotBlank() && found != null && found.q != q) LinearWavyProgressIndicator(Modifier.fillMaxWidth())
            }
            LazyColumn(
                Modifier.widthIn(max = 600.dp).fillMaxSize(),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(ListItemDefaults.SegmentedGap),
            ) {
                when {
                    noRegion -> message(R.string.search_no_region, R.string.search_load_region, on.regions)
                    q.isBlank() -> idle(field, recents, start, on)
                    found == null -> item { Box(Modifier.fillMaxWidth().padding(32.dp), Alignment.Center) { LoadingIndicator(Modifier.size(72.dp)) } }
                    found.err != null -> message(found.err.text, R.string.retry, on.retry)
                    found.hits.isEmpty() -> if (found.q == q) message(R.string.search_none)
                    else -> hits(found.hits, on.pick)
                }
            }
        }
    }
}

@Composable
private fun Field(field: TextFieldState, start: Boolean, on: SearchActions) {
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    TextField(
        state = field,
        modifier = Modifier.padding(start = 12.dp, end = 12.dp, top = 8.dp).widthIn(max = 600.dp).fillMaxWidth().heightIn(min = 64.dp).focusRequester(focus),
        textStyle = MaterialTheme.typography.titleLarge,
        placeholder = { Text(stringResource(if (start) R.string.search_hint_start else R.string.search_hint), style = MaterialTheme.typography.titleLarge) },
        leadingIcon = { IconButton(on.back) { Icon(painterResource(R.drawable.ic_back), stringResource(R.string.back)) } },
        trailingIcon = if (field.text.isEmpty()) null else {
            { IconButton({ field.clearText() }) { Icon(painterResource(R.drawable.ic_close), stringResource(R.string.search_clear)) } }
        },
        lineLimits = TextFieldLineLimits.SingleLine,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        onKeyboardAction = { on.enter() },
        shape = CircleShape,
        colors = TextFieldDefaults.colors(
            focusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHighest,
            unfocusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHighest,
            focusedIndicatorColor = Color.Transparent,
            unfocusedIndicatorColor = Color.Transparent,
        ),
    )
}

private fun LazyListScope.idle(field: TextFieldState, recents: List<Hit>, start: Boolean, on: SearchActions) {
    if (start) item {
        SegmentedListItem(
            onClick = { on.pick(null) },
            shapes = ListItemDefaults.segmentedShapes(0, 1),
            modifier = Modifier.padding(bottom = 8.dp),
            leadingContent = { Icon(painterResource(R.drawable.ic_locate), null) },
            colors = ListItemDefaults.segmentedColors(containerColor = MaterialTheme.colorScheme.primaryContainer),
        ) { Text(stringResource(R.string.search_my_location), style = MaterialTheme.typography.titleMediumEmphasized) }
    }
    item {
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            CATEGORIES.forEach { (label, kind) ->
                val word = stringResource(label)
                FilledTonalButton({ field.setTextAndPlaceCursorAtEnd(word) }, ButtonDefaults.shapes(), Modifier.heightIn(min = 48.dp)) {
                    Icon(painterResource(placeIcon(kind)), null, Modifier.size(ButtonDefaults.IconSize))
                    Text(word, Modifier.padding(start = ButtonDefaults.IconSpacing))
                }
            }
        }
    }
    if (recents.isEmpty()) return
    item {
        Row(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.search_recents),
                Modifier.weight(1f).padding(start = 4.dp).semantics { heading() },
                style = MaterialTheme.typography.titleMediumEmphasized,
            )
            TextButton(on.clearRecents, ButtonDefaults.shapes()) { Text(stringResource(R.string.search_recents_clear)) }
        }
    }
    hits(recents, on.pick)
}

private fun LazyListScope.hits(hits: List<Hit>, pick: (Hit) -> Unit) {
    itemsIndexed(hits) { i, h ->
        val distance = h.distM?.let { LocalResources.current.distance(it) }
        // Bei großer Schrift nähme die Entfernung rechts dem Namen den Platz.
        val below = LocalDensity.current.fontScale > 1.3f
        val sub = listOfNotNull(h.area.ifEmpty { null }, distance.takeIf { below }).joinToString("\n")
        SegmentedListItem(
            onClick = { pick(h) },
            shapes = ListItemDefaults.segmentedShapes(i, hits.size),
            leadingContent = { Icon(painterResource(placeIcon(h.kind)), null, tint = MaterialTheme.colorScheme.primary) },
            supportingContent = if (sub.isEmpty()) null else { { Text(sub) } },
            trailingContent = if (distance == null || below) null else { { Text(distance, style = MaterialTheme.typography.labelLarge) } },
            verticalAlignment = Alignment.CenterVertically,
            colors = ListItemDefaults.segmentedColors(containerColor = MaterialTheme.colorScheme.surfaceBright),
        ) { Text(h.name, style = MaterialTheme.typography.titleMedium) }
    }
}

private fun LazyListScope.message(text: Int, action: Int? = null, onAction: () -> Unit = {}) {
    item {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 32.dp).semantics { liveRegion = LiveRegionMode.Polite },
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(stringResource(text), style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
            action?.let { Button(onAction, ButtonDefaults.shapes()) { Text(stringResource(it)) } }
        }
    }
}
