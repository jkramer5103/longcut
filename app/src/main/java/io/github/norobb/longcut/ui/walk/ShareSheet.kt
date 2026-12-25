package io.github.norobb.longcut.ui.walk

import android.content.ClipData
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import io.github.norobb.longcut.App
import io.github.norobb.longcut.BuildConfig
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Core
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.data.canTrim
import io.github.norobb.longcut.data.gpx
import io.github.norobb.longcut.data.isLoop
import io.github.norobb.longcut.data.shareLink
import io.github.norobb.longcut.data.trim
import io.github.norobb.longcut.data.visiblePois
import java.io.File

/** Teilen als GPX oder Link. [hide] = Start und Ziel anfangs verbergen (eigene Wege). */
@Composable
fun ShareSheet(
    route: Route,
    title: String,
    onClose: () -> Unit,
    hide: Boolean = false,
    /** Null = das eingestellte Fortbewegungsmittel. */
    profile: Profile? = null,
) {
    val ctx = LocalContext.current
    val mode = profile ?: remember { (ctx.applicationContext as App).store.settings().profile }
    var hideStart by rememberSaveable { mutableStateOf(hide) }
    var hideEnd by rememberSaveable { mutableStateOf(hide) }
    val generic = stringResource(R.string.share_generic_name)
    ModalBottomSheet(onDismissRequest = onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        ShareContent(
            route.line, hideStart, hideEnd, Core.hasServer,
            onHide = { s, e -> hideStart = s; hideEnd = e },
            onGpx = {
                // Der Zielname würde das verborgene Ziel verraten.
                val name = if (hideEnd && canTrim(route.line)) generic else title
                sendGpx(ctx, gpx(name, trim(route.line, hideStart, hideEnd), visiblePois(route, hideStart, hideEnd)))
            },
            onLink = { send(ctx, Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, shareLink(BuildConfig.SERVER, mode, trim(route.line, hideStart, hideEnd)))) },
        )
    }
}

private fun send(ctx: Context, i: Intent) = ctx.startActivity(Intent.createChooser(i, null))

private fun sendGpx(ctx: Context, text: String) {
    val file = File(File(ctx.cacheDir, "share").apply { mkdirs() }, "longcut.gpx")
    file.writeText(text)
    val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.share", file)
    val i = Intent(Intent.ACTION_SEND).setType("application/gpx+xml").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    // Ohne ClipData erhält die Vorschau im Teilen-Dialog kein Leserecht.
    i.clipData = ClipData.newRawUri(null, uri)
    send(ctx, i)
}

@Composable
fun ShareContent(
    line: List<LatLon>,
    hideStart: Boolean,
    hideEnd: Boolean,
    hasLink: Boolean,
    onHide: (start: Boolean, end: Boolean) -> Unit,
    onGpx: () -> Unit,
    onLink: () -> Unit,
) {
    val possible = remember(line) { canTrim(line) }
    val loop = remember(line) { isLoop(line) }
    val shared = remember(line, hideStart, hideEnd) { trim(line, hideStart, hideEnd) }
    Column(
        Modifier.verticalScroll(rememberScrollState()).fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Column(Modifier.widthIn(max = 560.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(stringResource(R.string.share_title), Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineSmallEmphasized)
            val desc = stringResource(if (shared === line) R.string.share_preview_full else R.string.share_preview_cut)
            TrimPreview(line, shared, Modifier.fillMaxWidth().height(160.dp).semantics { contentDescription = desc })
            if (loop) {
                Toggle(stringResource(R.string.share_hide_both), possible && (hideStart || hideEnd), possible) { onHide(it, it) }
            } else {
                Toggle(stringResource(R.string.share_hide_start), possible && hideStart, possible) { onHide(it, hideEnd) }
                Toggle(stringResource(R.string.share_hide_end), possible && hideEnd, possible) { onHide(hideStart, it) }
            }
            Text(stringResource(if (possible) R.string.share_hide_note else R.string.share_too_short), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Button(onGpx, Modifier.fillMaxWidth().heightIn(min = 56.dp)) { Text(stringResource(R.string.share_gpx)) }
            if (hasLink) {
                OutlinedButton(onLink, Modifier.fillMaxWidth().heightIn(min = 56.dp)) { Text(stringResource(R.string.share_link)) }
                Text(stringResource(R.string.share_link_note), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

@Composable
private fun Toggle(label: String, on: Boolean, enabled: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).toggleable(on, enabled, Role.Switch, onValueChange = onChange),
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
        Switch(on, null, enabled = enabled)
    }
}
