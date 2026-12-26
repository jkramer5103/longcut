package io.github.norobb.longcut.map

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import org.maplibre.android.offline.OfflineManager

private const val CACHE_BYTES = 100L * 1024 * 1024

/** Deckelt, was von den Netzkacheln auf dem Gerät liegen bleibt. */
internal fun limitCache(ctx: Context) = OfflineManager.getInstance(ctx).setMaximumAmbientCacheSize(
    CACHE_BYTES,
    object : OfflineManager.FileSourceCallback {
        override fun onSuccess() {}
        override fun onError(message: String) {
            android.util.Log.w("Longcut", "Kachelspeicher: $message")
        }
    },
)

@Composable
private fun rememberConnected(): Boolean {
    val net = LocalContext.current.getSystemService(ConnectivityManager::class.java)
    var on by remember { mutableStateOf(net.activeNetwork != null) }
    DisposableEffect(net) {
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) { on = true }
            override fun onLost(network: Network) { on = false }
        }
        net.registerDefaultNetworkCallback(callback)
        onDispose { net.unregisterNetworkCallback(callback) }
    }
    return on
}

/** Über der Karte: wem die Kacheln gehören, und warum außerhalb der Regionen nichts kommt. */
@Composable
internal fun BoxScope.MapNotes(inset: IntArray, regions: Boolean, online: Boolean, imagery: List<String> = emptyList()) {
    val d = LocalDensity.current
    val bottom = with(d) { maxOf(inset[3], WindowInsets.navigationBars.getBottom(this)).toDp() }
    val credit = listOfNotNull(
        "© OpenStreetMap, Protomaps".takeIf { regions },
        "OpenFreeMap © OpenMapTiles Data from OpenStreetMap".takeIf { online },
    ) + imagery
    if (credit.isNotEmpty()) Surface(
        Modifier.align(Alignment.BottomStart).padding(start = with(d) { inset[0].toDp() } + 8.dp, bottom = bottom + 4.dp, end = 8.dp),
        shape = RoundedCornerShape(6.dp),
        color = MaterialTheme.colorScheme.surface.copy(alpha = 0.85f),
        // Zur halb durchsichtigen Fläche kennt das Thema keine Schriftfarbe, im Dunkeln wäre sie schwarz.
        contentColor = MaterialTheme.colorScheme.onSurface,
    ) {
        Text(credit.joinToString("\n"), Modifier.padding(horizontal = 6.dp, vertical = 2.dp), style = MaterialTheme.typography.labelSmall)
    }
    if ((online || imagery.isNotEmpty()) && !rememberConnected()) OfflineNote(
        Modifier.align(Alignment.Center).padding(start = with(d) { inset[0].toDp() }),
        if (imagery.isEmpty()) R.string.map_offline else R.string.map_satellite_offline,
    )
}

@Composable
fun OfflineNote(modifier: Modifier = Modifier, @StringRes text: Int = R.string.map_offline) {
    Surface(modifier.padding(20.dp).widthIn(max = 400.dp), shape = RoundedCornerShape(12.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
        Text(stringResource(text), Modifier.padding(16.dp).semantics { liveRegion = LiveRegionMode.Polite }, style = MaterialTheme.typography.bodyLarge)
    }
}
