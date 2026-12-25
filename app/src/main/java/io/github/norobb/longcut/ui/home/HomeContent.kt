package io.github.norobb.longcut.ui.home

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ButtonGroupDefaults
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.FloatingActionButtonMenu
import androidx.compose.material3.FloatingActionButtonMenuItem
import androidx.compose.material3.HorizontalFloatingToolbar
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.ToggleButton
import androidx.compose.material3.ToggleButtonDefaults
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.ui.Page
import io.github.norobb.longcut.ui.Sign
import io.github.norobb.longcut.ui.sign.PlainButton
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.ui.icon
import io.github.norobb.longcut.ui.label
import kotlin.math.roundToInt

private val ROUND_MINUTES = listOf(30, 60, 90)

data class HomeUi(
    val profile: Profile,
    val notice: Notice? = null,
    /** Ohne Region gibt es keinen Rundweg. */
    val hasRegion: Boolean = true,
    /** Genauigkeit in Metern, nur für [Notice.INACCURATE]. */
    val accuracy: Double = 0.0,
    val found: Boolean = true,
    /** Nur mit eingerichtetem KI-Konto gibt es den Wunsch in Worten. */
    val wish: Boolean = false,
)

class HomeActions(
    val search: () -> Unit = {},
    val profile: (Profile) -> Unit = {},
    val locate: () -> Unit = {},
    val round: (Int) -> Unit = {},
    val open: (Page) -> Unit = {},
    val act: (Notice) -> Unit = {},
    val dismiss: (Notice) -> Unit = {},
    /** Verdeckter Rand in Pixeln: links, oben, rechts, unten. */
    val inset: (IntArray) -> Unit = {},
)

/** Bedienung über der Karte. Hochkant oben Suche und unten Werkzeuge, ab 600 dp Breite alles links. */
@Composable
fun HomeContent(ui: HomeUi, on: HomeActions, menuOpen: Boolean = false) {
    var open by rememberSaveable { mutableStateOf(menuOpen) }
    BackHandler(open) { open = false }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 600.dp
        val density = LocalDensity.current
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        var topEnd by remember { mutableIntStateOf(0) }
        var bottomStart by remember { mutableIntStateOf(height) }
        var sideEnd by remember { mutableIntStateOf(0) }
        fun report() = on.inset(if (wide) intArrayOf(sideEnd, 0, 0, 0) else intArrayOf(0, topEnd, 0, (height - bottomStart).coerceAtLeast(0)))

        if (open) Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { open = false } })

        val top: @Composable () -> Unit = {
            SearchButton(on.search)
            if (ui.wish) PlainButton({ on.open(Page.Wish) }, Modifier.widthIn(max = 600.dp).fillMaxWidth().background(Sign.sheet, RoundedCornerShape(12.dp))) {
                Text(stringResource(R.string.ai_wish_title))
            }
            NoticeBar(ui, on)
        }
        val toolbar: @Composable () -> Unit = {
            Toolbar(ui.profile, on, Modifier.padding(bottom = 12.dp))
        }
        val actions: @Composable () -> Unit = {
            Row(verticalAlignment = Alignment.Bottom) {
                FloatingActionButton(
                    on.locate,
                    Modifier.padding(bottom = 16.dp),
                    containerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    contentColor = if (ui.found) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                ) { Icon(painterResource(R.drawable.ic_locate), stringResource(R.string.home_locate)) }
                if (ui.hasRegion) RoundMenu(open, { open = it }, on.round) else Spacer(Modifier.width(16.dp))
            }
        }

        if (wide) {
            Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                Column(
                    Modifier.width(420.dp).fillMaxHeight().onGloballyPositioned { sideEnd = it.boundsInRoot().right.roundToInt(); report() },
                    verticalArrangement = Arrangement.SpaceBetween,
                ) {
                    Column(
                        Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) { top() }
                    Column(Modifier.padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Credit(on.open)
                        toolbar()
                    }
                }
                Box(Modifier.align(Alignment.BottomEnd)) { actions() }
            }
        } else {
            Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                // Bei großer Schrift scrollt der obere Teil, statt unter die Werkzeuge zu geraten.
                val free = with(density) { bottomStart.toDp() } - 48.dp
                Column(
                    Modifier.align(Alignment.TopCenter).heightIn(max = free.coerceAtLeast(120.dp))
                        .onGloballyPositioned { topEnd = it.boundsInRoot().bottom.roundToInt(); report() }
                        .verticalScroll(rememberScrollState()).padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) { top() }
                Column(
                    Modifier.align(Alignment.BottomCenter).fillMaxWidth()
                        // Das offene Menü ist nur kurz da und soll den Ausschnitt nicht verschieben.
                        .onGloballyPositioned { if (!open) { bottomStart = it.boundsInRoot().top.roundToInt(); report() } },
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    // Bei großer Schrift bekommt die Nennung eine eigene Zeile. Kein FlowRow: Das FAB-Menü
                    // verträgt dessen Vorabmessung nicht und verschwindet.
                    val credit: @Composable () -> Unit = { Box(Modifier.padding(start = 12.dp, bottom = 12.dp)) { Credit(on.open) } }
                    if (LocalDensity.current.fontScale > 1.3f) {
                        Box(Modifier.align(Alignment.End)) { actions() }
                        Box(Modifier.align(Alignment.Start)) { credit() }
                    } else {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
                            Box(Modifier.weight(1f)) { credit() }
                            actions()
                        }
                    }
                    toolbar()
                }
            }
        }
    }
}

@Composable
private fun SearchButton(onClick: () -> Unit) {
    Surface(
        onClick = onClick,
        modifier = Modifier.widthIn(max = 600.dp).fillMaxWidth().semantics { role = Role.Button },
        shape = CircleShape,
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        shadowElevation = 6.dp,
    ) {
        Row(Modifier.heightIn(min = 72.dp).padding(horizontal = 24.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.ic_search), null, Modifier.size(28.dp), tint = MaterialTheme.colorScheme.primary)
            Text(stringResource(R.string.home_search), Modifier.padding(start = 16.dp), style = MaterialTheme.typography.titleLargeEmphasized)
        }
    }
}

private fun Notice.text() = when (this) {
    Notice.NO_REGION -> R.string.home_no_region
    Notice.ASK -> R.string.home_ask
    Notice.BLOCKED -> R.string.home_blocked
    Notice.APPROXIMATE -> R.string.home_approximate
    Notice.OFF -> R.string.home_off
    Notice.SEARCHING -> R.string.home_searching
    Notice.OUTSIDE -> R.string.home_outside
    Notice.INACCURATE -> R.string.home_inaccurate
    Notice.LONG_PRESS -> R.string.home_long_press
}

private fun Notice.action() = when (this) {
    Notice.NO_REGION -> R.string.home_load_region
    Notice.ASK -> R.string.home_allow
    Notice.BLOCKED -> R.string.home_app_settings
    Notice.APPROXIMATE -> R.string.home_allow_precise
    Notice.OFF -> R.string.home_turn_on
    Notice.OUTSIDE -> R.string.home_regions_show
    Notice.SEARCHING, Notice.INACCURATE, Notice.LONG_PRESS -> null
}

@Composable
private fun NoticeBar(ui: HomeUi, on: HomeActions) {
    val spec = MaterialTheme.motionScheme.defaultEffectsSpec<Float>()
    val res = LocalResources.current
    AnimatedContent(ui.notice, transitionSpec = { fadeIn(spec) togetherWith fadeOut(spec) }, label = "notice") { n ->
        if (n == null) return@AnimatedContent
        val small = n == Notice.SEARCHING
        Surface(
            modifier = Modifier.widthIn(max = 600.dp).then(if (small) Modifier else Modifier.fillMaxWidth())
                .semantics { liveRegion = LiveRegionMode.Polite },
            shape = if (small) CircleShape else MaterialTheme.shapes.extraLarge,
            color = if (n == Notice.LONG_PRESS || small) MaterialTheme.colorScheme.surfaceContainerHigh else MaterialTheme.colorScheme.secondaryContainer,
            shadowElevation = 3.dp,
        ) {
            if (small) {
                Row(Modifier.padding(start = 8.dp, end = 20.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    LoadingIndicator(Modifier.size(40.dp))
                    Text(stringResource(n.text()), Modifier.padding(start = 8.dp), style = MaterialTheme.typography.labelLarge)
                }
            } else {
                Row(Modifier.padding(start = 20.dp, top = 4.dp, end = 4.dp, bottom = 12.dp)) {
                    Column(Modifier.weight(1f).padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            if (n == Notice.INACCURATE) stringResource(n.text(), res.distance(ui.accuracy)) else stringResource(n.text()),
                            style = MaterialTheme.typography.bodyLarge,
                        )
                        n.action()?.let { a ->
                            FilledTonalButton(
                                { on.act(n) },
                                ButtonDefaults.shapes(),
                                colors = ButtonDefaults.buttonColors(),
                            ) { Text(stringResource(a)) }
                        }
                    }
                    // Ohne Region geht nichts, dieser Hinweis bleibt.
                    if (n != Notice.NO_REGION) IconButton({ on.dismiss(n) }) {
                        Icon(painterResource(R.drawable.ic_close), stringResource(R.string.close))
                    } else Spacer(Modifier.width(16.dp))
                }
            }
        }
    }
}

@Composable
private fun Credit(open: (Page) -> Unit) {
    val desc = stringResource(R.string.home_credit_desc)
    Surface(
        onClick = { open(Page.Sources) },
        modifier = Modifier.semantics { role = Role.Button; contentDescription = desc },
        shape = CircleShape,
        color = MaterialTheme.colorScheme.surface.copy(alpha = 0.85f),
    ) { Text(stringResource(R.string.map_credit), Modifier.padding(horizontal = 10.dp, vertical = 4.dp).clearAndSetSemantics {}, style = MaterialTheme.typography.labelSmall) }
}

@Composable
private fun RoundMenu(open: Boolean, setOpen: (Boolean) -> Unit, round: (Int) -> Unit) {
    val state = stringResource(if (open) R.string.home_menu_open else R.string.home_menu_closed)
    FloatingActionButtonMenu(
        expanded = open,
        button = {
            ExtendedFloatingActionButton(
                onClick = { setOpen(!open) },
                modifier = Modifier.heightIn(min = 72.dp).semantics { stateDescription = state },
                shape = if (open) CircleShape else MaterialTheme.shapes.extraLarge,
                containerColor = MaterialTheme.colorScheme.primary,
                contentColor = MaterialTheme.colorScheme.onPrimary,
            ) {
                Icon(painterResource(if (open) R.drawable.ic_close else R.drawable.ic_loop), null, Modifier.size(28.dp))
                Text(stringResource(R.string.home_round), Modifier.padding(start = 12.dp), style = MaterialTheme.typography.titleMediumEmphasized)
            }
        },
    ) {
        ROUND_MINUTES.forEach { min ->
            FloatingActionButtonMenuItem(
                onClick = { setOpen(false); round(min) },
                text = { Text(stringResource(R.string.home_minutes, min), style = MaterialTheme.typography.titleMediumEmphasized) },
                icon = { Icon(painterResource(R.drawable.ic_clock), null) },
            )
        }
    }
}

@Composable
private fun Toolbar(active: Profile, on: HomeActions, modifier: Modifier) {
    BoxWithConstraints(modifier.fillMaxWidth(), Alignment.Center) {
        // Der Name der aktiven Art passt nur bei genug Platz; sonst tragen Form und Farbe die Auswahl.
        val named = maxWidth >= 440.dp && LocalDensity.current.fontScale <= 1.15f
        HorizontalFloatingToolbar(expanded = true, contentPadding = PaddingValues(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween)) {
                Profile.entries.forEachIndexed { i, p ->
                    val name = stringResource(p.label)
                    ToggleButton(
                        checked = p == active,
                        onCheckedChange = { on.profile(p) },
                        modifier = Modifier.heightIn(min = 48.dp).widthIn(min = 48.dp).semantics { role = Role.RadioButton; contentDescription = name },
                        shapes = when (i) {
                            0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                            Profile.entries.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                            else -> ButtonGroupDefaults.connectedMiddleButtonShapes()
                        },
                        colors = ToggleButtonDefaults.colors(containerColor = MaterialTheme.colorScheme.surfaceContainerHighest, checkedContainerColor = MaterialTheme.colorScheme.primary, checkedContentColor = MaterialTheme.colorScheme.onPrimary),
                        // Vier Arten und drei Knöpfe müssen auch auf 360 dp nebeneinander passen.
                        contentPadding = PaddingValues(horizontal = 8.dp),
                    ) {
                        Icon(painterResource(p.icon), null)
                        if (named && p == active) Text(name, Modifier.padding(start = 6.dp), maxLines = 1)
                    }
                }
            }
            VerticalDivider(Modifier.padding(horizontal = 8.dp).heightIn(max = 32.dp))
            listOf(
                Triple(Page.Walks, R.drawable.ic_history, R.string.home_walks),
                Triple(Page.Regions, R.drawable.ic_map, R.string.home_regions),
                Triple(Page.Settings, R.drawable.ic_settings, R.string.home_settings),
            ).forEach { (page, icon, text) ->
                IconButton({ on.open(page) }) { Icon(painterResource(icon), stringResource(text)) }
            }
        }
    }
}
