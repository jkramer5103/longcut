package io.github.norobb.longcut.ui

import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import io.github.norobb.longcut.R
import io.github.norobb.longcut.UpdateError
import io.github.norobb.longcut.UpdateState
import io.github.norobb.longcut.Updater
import io.github.norobb.longcut.data.Release

val UpdateError.text: Int
    get() = when (this) {
        UpdateError.NET -> R.string.update_err_net; UpdateError.BAD -> R.string.update_err_bad
        UpdateError.OLDER -> R.string.update_err_older; UpdateError.INSTALL -> R.string.update_err_install
    }

/** What is offered: a newer version, a CI run, or another kind of the version at hand. */
@Composable
fun Release.title(): String {
    val name = when {
        run > 0 -> stringResource(R.string.update_ci, run)
        sameCode -> "Longcut $version"
        else -> stringResource(R.string.update_available, version)
    }
    return if (debug) "$name · Debug" else name
}

/** Meldet eine neue Fassung mit ihren Anmerkungen; installiert wird auf Tipp. */
@Composable
fun UpdateDialog(u: Updater) {
    if (u.dismissed) return
    val state = u.state
    val r: Release = when (state) {
        is UpdateState.Available -> state.release
        is UpdateState.Downloading -> state.release
        is UpdateState.Ready -> state.release
        // A failed download or install must not close the dialog without a word.
        is UpdateState.Failed -> state.release ?: return
        else -> return
    }
    AlertDialog(
        onDismissRequest = { u.dismissed = true },
        title = { Text(r.title()) },
        text = { Text(if (state is UpdateState.Failed) stringResource(state.error.text) else r.notes, Modifier.verticalScroll(rememberScrollState())) },
        confirmButton = {
            when (state) {
                is UpdateState.Ready -> TextButton({ u.install(r) }) { Text(stringResource(R.string.update_install)) }
                is UpdateState.Downloading -> TextButton({}, enabled = false) { Text(stringResource(R.string.update_downloading)) }
                is UpdateState.Failed -> when (state.error) {
                    UpdateError.NET -> TextButton({ u.download(r) }) { Text(stringResource(R.string.update_download)) }
                    UpdateError.INSTALL -> TextButton({ u.install(r) }) { Text(stringResource(R.string.update_install)) }
                    UpdateError.BAD, UpdateError.OLDER -> {}
                }
                else -> TextButton({ u.download(r) }) { Text(stringResource(R.string.update_download)) }
            }
        },
        dismissButton = { TextButton({ u.dismissed = true }) { Text(stringResource(R.string.update_later)) } },
    )
}
