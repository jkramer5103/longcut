package io.github.norobb.longcut.ui.home

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.norobb.longcut.data.canLocate
import io.github.norobb.longcut.map.MapState
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.Page
import java.lang.ref.WeakReference

/** Auf welcher Karte schon einmal zum Standort gefahren wurde; überlebt das Verlassen der Startseite. */
private var centered = WeakReference<MapState>(null)

private val PERMISSIONS = arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

@Composable
fun HomeOverlay(m: AppModel, map: MapState) {
    val ctx = LocalContext.current
    val activity = LocalActivity.current
    val prefs = remember { ctx.getSharedPreferences("home", Context.MODE_PRIVATE) }
    // Zählt hoch, wenn sich Berechtigung oder Standortschalter geändert haben können.
    var changed by remember { mutableIntStateOf(0) }
    var blocked by rememberSaveable { mutableStateOf(false) }
    var dismissed by rememberSaveable { mutableStateOf(if (prefs.getBoolean("hint", false)) listOf(Notice.LONG_PRESS) else emptyList()) }

    val fine = remember(changed) { canLocate(ctx) }
    val coarse = remember(changed) { ctx.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED }
    val enabled = remember(changed) { ctx.getSystemService(LocationManager::class.java).isLocationEnabled }
    val here = m.here
    val access = access(fine, coarse, blocked, enabled, here != null)
    val notice = notice(access, here, m.regions, dismissed.toSet())

    LifecycleResumeEffect(Unit) { changed++; onPauseOrDispose {} }
    DisposableEffect(Unit) {
        val r = object : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) { changed++ } }
        ctx.registerReceiver(r, IntentFilter(LocationManager.MODE_CHANGED_ACTION))
        onDispose { ctx.unregisterReceiver(r) }
    }

    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        changed++
        if (canLocate(ctx)) m.locate(true)
        else blocked = activity?.shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_FINE_LOCATION) == false
    }
    fun settings(a: Activity?, i: Intent) { a?.startActivity(i) }
    fun locate() {
        when (access) {
            Access.ASK, Access.APPROXIMATE -> ask.launch(PERMISSIONS)
            Access.BLOCKED -> settings(activity, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", ctx.packageName, null)))
            Access.OFF -> settings(activity, Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
            Access.SEARCHING, Access.FOUND -> here?.let { map.go(it.at, 15.0) }
        }
    }

    var inset by remember { mutableStateOf<List<Int>?>(null) }
    LaunchedEffect(here != null, inset != null) {
        if (here != null && inset != null && centered.get() !== map) {
            centered = WeakReference(map)
            map.go(here.at, 15.0)
        }
    }

    HomeContent(
        HomeUi(m.settings.profile, notice, m.regions?.isEmpty() != true, here?.acc ?: 0.0, access == Access.FOUND, m.ai != null, m.store.spots(), m.settings.satellite),
        HomeActions(
            search = { m.open(Page.Search()) },
            profile = { p -> m.update { it.copy(profile = p) } },
            locate = ::locate,
            // Ohne Standort gäbe es nur „kein Standort“; dann lieber gleich den Weg dorthin anbieten.
            round = { if (access == Access.FOUND || access == Access.SEARCHING) m.roundTrip(it) else locate() },
            open = m::open,
            act = { if (it == Notice.NO_REGION || it == Notice.OUTSIDE) m.open(Page.Regions) else locate() },
            dismiss = {
                dismissed = dismissed + it
                if (it == Notice.LONG_PRESS) prefs.edit().putBoolean("hint", true).apply()
            },
            inset = { map.inset = it; inset = it.toList() },
            spot = { m.goTo(it) },
            satellite = { m.update { it.copy(satellite = !it.satellite) } },
        ),
    )
}
