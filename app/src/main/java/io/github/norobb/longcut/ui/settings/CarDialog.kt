package io.github.norobb.longcut.ui.settings

import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.CarInstall
import io.github.norobb.longcut.CarStep
import io.github.norobb.longcut.R
import io.github.norobb.longcut.SHIZUKU_APP
import io.github.norobb.longcut.Updater
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.ui.Sign
import kotlinx.coroutines.launch

private const val GET_SHIZUKU = "https://shizuku.rikka.app/download/"

/** One button: the next thing to do until the car shows Longcut. */
@Composable
fun CarDialog(step: CarStep, updater: Updater, close: () -> Unit) {
    val ctx = LocalContext.current
    val web = LocalUriHandler.current
    val scope = rememberCoroutineScope()
    var failed by remember(step) { mutableStateOf(false) }
    // Nothing shows for a second or two; a second tap would end the installation the first one started.
    var busy by remember { mutableStateOf(false) }
    val guiding = Guide.state.collectAsState().value != null
    fun openShizuku() {
        ctx.packageManager.getLaunchIntentForPackage(SHIZUKU_APP)?.let { runCatching { ctx.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } }
    }
    val (text, button) = when (step) {
        CarStep.ON -> R.string.car_on_long to null
        CarStep.GET_SHIZUKU -> R.string.car_get to R.string.car_get_action
        CarStep.START_SHIZUKU -> R.string.car_start to R.string.car_open_shizuku
        CarStep.ALLOW -> R.string.car_allow to R.string.car_allow_action
        CarStep.ALLOW_THERE -> R.string.car_refused to R.string.car_open_shizuku
        CarStep.READY -> R.string.car_ready to R.string.car_ready_action
    }
    AlertDialog(
        onDismissRequest = close,
        title = { Text("Android Auto") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), Arrangement.spacedBy(12.dp)) {
                Text(stringResource(text))
                if (step == CarStep.READY && guiding) Text(stringResource(R.string.car_guiding), color = Sign.rowan)
                if (failed) Text(stringResource(R.string.car_failed), color = Sign.rowan)
                Text(stringResource(R.string.car_note), style = MaterialTheme.typography.bodySmall)
            }
        },
        confirmButton = {
            if (button != null) TextButton(
                {
                    when (step) {
                        CarStep.GET_SHIZUKU -> runCatching { web.openUri(GET_SHIZUKU) }
                        CarStep.START_SHIZUKU, CarStep.ALLOW_THERE -> openShizuku()
                        CarStep.ALLOW -> CarInstall.askPermission()
                        CarStep.READY -> {
                            busy = true
                            failed = false
                            scope.launch {
                                failed = !updater.enableForCar()
                                busy = false
                            }
                        }
                        CarStep.ON -> {}
                    }
                },
                enabled = step != CarStep.READY || !guiding && !busy,
            ) { Text(stringResource(button)) }
        },
        dismissButton = { TextButton(close) { Text(stringResource(R.string.close)) } },
    )
}
