package io.github.norobb.longcut.ui.regions

import android.text.format.Formatter
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearWavyProgressIndicator
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MediumFlexibleTopAppBar
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedListItem
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.App
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Meta
import io.github.norobb.longcut.data.Catalog
import io.github.norobb.longcut.data.Load
import io.github.norobb.longcut.data.LoadError
import io.github.norobb.longcut.data.RegionInfo
import io.github.norobb.longcut.ui.AppModel
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

data class RegionRow(
    val id: String,
    val name: String,
    val date: String,
    val size: Long,
    val installed: Boolean,
    /** Im Release liegt ein neuerer Stand. */
    val newer: Boolean = false,
    /** Laden ginge erst mit einer neueren App. */
    val needsApp: Boolean = false,
    val load: Load? = null,
)

data class RegionsState(
    val rows: List<RegionRow> = emptyList(),
    val catalog: Catalog = Catalog.IDLE,
    val importing: Boolean = false,
    val importError: LoadError? = null,
)

class RegionActions(
    val load: (String) -> Unit = {},
    val pause: (String) -> Unit = {},
    val discard: (String) -> Unit = {},
    val delete: (String) -> Unit = {},
    val retry: () -> Unit = {},
    val import: () -> Unit = {},
)

fun regionRows(installed: List<Meta>, sizeOf: (String) -> Long, offers: List<RegionInfo>, loads: Map<String, Load>): List<RegionRow> =
    (installed.map { it.id } + offers.map { it.id } + loads.keys).distinct().map { id ->
        val have = installed.firstOrNull { it.id == id }
        val offer = offers.firstOrNull { it.id == id }
        val load = loads[id]
        RegionRow(
            id = id,
            name = offer?.label() ?: have?.name ?: load?.name ?: id,
            date = have?.osmDate ?: offer?.osmDate.orEmpty(),
            size = if (have != null) sizeOf(id) else offer?.size ?: load?.total ?: 0,
            installed = have != null,
            newer = have != null && offer != null && !offer.tooNew && offer.osmDate > have.osmDate,
            needsApp = offer?.tooNew == true && (have == null || offer.osmDate > have.osmDate),
            load = load,
        )
    }.sortedWith(compareBy({ !it.installed }, { it.name }))

/** Zustand und Aktionen für die Regionenseite und den ersten Start. */
@Composable
fun rememberRegions(m: AppModel): Pair<RegionsState, RegionActions> {
    val ctx = LocalContext.current.applicationContext
    val loader = (ctx as App).regionLoader
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) loader.import { ctx.contentResolver.openInputStream(uri) }
    }
    LaunchedEffect(loader) {
        loader.onChange = { m.reloadRegions() }
        m.reloadRegions()
    }
    val state = RegionsState(
        regionRows(m.regions.orEmpty(), loader::sizeOf, loader.offers, loader.loads),
        loader.catalog, loader.importing, loader.importError,
    )
    // „*/*“, weil .longcut keinem bekannten Typ zugeordnet ist.
    return state to RegionActions(loader::start, loader::pause, loader::discard, loader::delete, loader::refresh) { pick.launch(arrayOf("*/*")) }
}

@Composable
fun RegionsPage(m: AppModel) {
    val (state, actions) = rememberRegions(m)
    RegionsContent(state, actions, m::back)
}

@Composable
fun RegionsContent(state: RegionsState, actions: RegionActions, onBack: () -> Unit, askDelete: String? = null) {
    val scroll = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    Scaffold(
        modifier = Modifier.nestedScroll(scroll.nestedScrollConnection),
        topBar = {
            MediumFlexibleTopAppBar(
                title = { Text(stringResource(R.string.region_title), Modifier.semantics { heading() }) },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(painterResource(R.drawable.ic_back), stringResource(R.string.back)) }
                },
                scrollBehavior = scroll,
            )
        },
    ) { inner ->
        Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(inner), Alignment.TopCenter) {
            RegionList(state, actions, Modifier.widthIn(max = 600.dp).padding(horizontal = 16.dp, vertical = 8.dp), askDelete)
        }
    }
}

@Composable
fun RegionList(state: RegionsState, actions: RegionActions, modifier: Modifier = Modifier, askDelete: String? = null) {
    var asking by rememberSaveable { mutableStateOf(askDelete) }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        if (state.rows.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(ListItemDefaults.SegmentedGap)) {
            state.rows.forEachIndexed { i, row ->
                SegmentedListItem(
                    shapes = ListItemDefaults.segmentedShapes(i, state.rows.size),
                    colors = ListItemDefaults.segmentedColors(containerColor = MaterialTheme.colorScheme.surfaceContainer),
                ) { Region(row, actions) { asking = row.id } }
            }
        }
        val note = MaterialTheme.typography.bodyLarge
        val quiet = MaterialTheme.colorScheme.onSurfaceVariant
        when (state.catalog) {
            Catalog.IDLE -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = actions.retry, shapes = ButtonDefaults.shapes()) { Label(R.drawable.ic_download, R.string.region_ask) }
                Text(stringResource(R.string.region_ask_why), style = MaterialTheme.typography.bodyMedium, color = quiet)
            }
            Catalog.LOADING -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                LoadingIndicator(Modifier.size(48.dp))
                Text(stringResource(R.string.region_asking), Modifier.weight(1f), style = note, color = quiet)
            }
            Catalog.OFFLINE, Catalog.BROKEN, Catalog.NEWER -> Column {
                val text = when (state.catalog) {
                    Catalog.OFFLINE -> R.string.region_unreachable
                    Catalog.BROKEN -> R.string.region_list_broken
                    else -> R.string.region_list_newer
                }
                Text(stringResource(text), Modifier.semantics { liveRegion = LiveRegionMode.Polite }, style = note)
                TextButton(onClick = actions.retry) { Text(stringResource(R.string.retry)) }
            }
            Catalog.OK -> if (state.rows.isEmpty()) Text(stringResource(R.string.region_none_offered), style = note, color = quiet)
        }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = actions.import, enabled = !state.importing, shapes = ButtonDefaults.shapes()) {
                Icon(painterResource(R.drawable.ic_import_file), null, Modifier.padding(end = 8.dp).size(20.dp))
                Text(stringResource(R.string.region_import))
            }
            if (state.importing) {
                Text(stringResource(R.string.region_importing), style = note)
                LinearWavyProgressIndicator(Modifier.fillMaxWidth())
            }
            state.importError?.let {
                Text(
                    stringResource(
                        when (it) {
                            LoadError.SPACE -> R.string.region_err_space
                            LoadError.NEWER -> R.string.region_needs_app
                            else -> R.string.region_err_import
                        },
                    ),
                    Modifier.semantics { liveRegion = LiveRegionMode.Polite }, color = MaterialTheme.colorScheme.error, style = note,
                )
            }
        }
    }
    state.rows.firstOrNull { it.id == asking && it.installed }?.let { row ->
        AlertDialog(
            onDismissRequest = { asking = null },
            title = { Text(stringResource(R.string.region_delete_title, row.name)) },
            text = { Text(stringResource(R.string.region_delete_text, size(row.size)), Modifier.verticalScroll(rememberScrollState())) },
            confirmButton = { TextButton(onClick = { asking = null; actions.delete(row.id) }) { Text(stringResource(R.string.delete)) } },
            dismissButton = { TextButton(onClick = { asking = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun size(bytes: Long): String = Formatter.formatShortFileSize(LocalContext.current, bytes)

private fun day(iso: String, locale: Locale) =
    runCatching { LocalDate.parse(iso).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)) }.getOrNull()

@Composable
private fun Region(row: RegionRow, actions: RegionActions, onDelete: () -> Unit) {
    val load = row.load
    Column(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Column(Modifier.semantics(mergeDescendants = true) {}) {
            Text(row.name, style = MaterialTheme.typography.titleLargeEmphasized, color = MaterialTheme.colorScheme.onSurface)
            day(row.date, LocalConfiguration.current.locales[0])?.let { Text(stringResource(R.string.region_date, it), style = MaterialTheme.typography.bodyMedium) }
            val size = if (row.size > 0) size(row.size) else null
            val line = if (row.installed) size?.let { stringResource(R.string.region_installed_size, it) } ?: stringResource(R.string.region_installed) else size
            line?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
        }
        if (load != null) {
            val f = if (load.total > 0) (load.done.toFloat() / load.total).coerceIn(0f, 1f) else 0f
            val label = stringResource(R.string.region_progress_desc, row.name)
            LinearWavyProgressIndicator(
                progress = { f },
                modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp).semantics { contentDescription = label },
                amplitude = { if (load.running) 1f else 0f },
            )
            Text(
                when {
                    load.running && load.total > 0 && load.done >= load.total -> stringResource(R.string.region_checking)
                    load.running -> stringResource(R.string.region_progress, size(load.done), size(load.total))
                    else -> stringResource(R.string.region_paused, size(load.done), size(load.total))
                },
                style = MaterialTheme.typography.bodyMedium,
            )
            load.error?.let {
                val text = when (it) {
                    LoadError.NET -> R.string.region_err_net
                    LoadError.SPACE -> R.string.region_err_space
                    LoadError.CORRUPT -> R.string.region_err_corrupt
                    LoadError.NEWER -> R.string.region_needs_app
                    LoadError.GONE -> R.string.region_err_gone
                }
                Text(stringResource(text), Modifier.semantics { liveRegion = LiveRegionMode.Polite }, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodyMedium)
            }
        }
        if (row.needsApp) Text(stringResource(R.string.region_needs_app), style = MaterialTheme.typography.bodyMedium)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            when {
                load?.running == true -> FilledTonalButton(onClick = { actions.pause(row.id) }, shapes = ButtonDefaults.shapes()) { Label(R.drawable.ic_pause, R.string.region_pause) }
                load != null -> {
                    Button(onClick = { actions.load(row.id) }, shapes = ButtonDefaults.shapes()) { Label(R.drawable.ic_play, R.string.region_resume) }
                    TextButton(onClick = { actions.discard(row.id) }) { Text(stringResource(R.string.region_discard)) }
                }
                !row.installed && !row.needsApp -> Button(onClick = { actions.load(row.id) }, shapes = ButtonDefaults.shapes()) { Label(R.drawable.ic_download, R.string.region_load) }
                row.newer -> Button(onClick = { actions.load(row.id) }, shapes = ButtonDefaults.shapes()) { Label(R.drawable.ic_refresh, R.string.region_update) }
            }
            if (row.installed) TextButton(onClick = onDelete) { Label(R.drawable.ic_delete, R.string.delete) }
        }
    }
}

@Composable
private fun Label(icon: Int, text: Int) {
    Icon(painterResource(icon), null, Modifier.padding(end = 8.dp).size(20.dp))
    Text(stringResource(text))
}
