package io.github.norobb.longcut.ui.home

import android.Manifest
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.norobb.longcut.R
import io.github.norobb.longcut.data.canLocate
import io.github.norobb.longcut.ui.AppModel

private val PERMISSIONS = arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

/** Where location stands, and [go], the step that gets it: ask, or open the settings page that is in the way. */
class LocationStep(val access: Access, val go: () -> Unit)

/** The words for [LocationStep.go]; null while there is nothing to do but wait. */
val Access.action: Int? get() = when (this) {
    Access.ASK -> R.string.home_allow
    Access.BLOCKED -> R.string.home_app_settings
    Access.APPROXIMATE -> R.string.home_allow_precise
    Access.OFF -> R.string.home_turn_on
    Access.SEARCHING, Access.FOUND -> null
}

@Composable
fun rememberLocationStep(m: AppModel): LocationStep {
    val ctx = LocalContext.current
    val activity = LocalActivity.current
    // Counts up when permission or the location switch may have changed.
    var changed by remember { mutableIntStateOf(0) }
    var blocked by rememberSaveable { mutableStateOf(false) }
    val fine = remember(changed) { canLocate(ctx) }
    val coarse = remember(changed) { ctx.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED }
    val enabled = remember(changed) { ctx.getSystemService(LocationManager::class.java).isLocationEnabled }
    val access = access(fine, coarse, blocked, enabled, m.here != null)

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
    return LocationStep(access) {
        when (access) {
            Access.ASK, Access.APPROXIMATE -> ask.launch(PERMISSIONS)
            Access.BLOCKED -> activity?.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", ctx.packageName, null)))
            Access.OFF -> activity?.startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
            Access.SEARCHING, Access.FOUND -> {}
        }
    }
}
