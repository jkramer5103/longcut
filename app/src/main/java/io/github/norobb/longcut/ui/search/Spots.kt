package io.github.norobb.longcut.ui.search

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.data.Spot
import io.github.norobb.longcut.ui.sign.PlainButton

val Spot.label: Int
    get() = when (this) { Spot.HOME -> R.string.spot_home; Spot.WORK -> R.string.spot_work; Spot.SCHOOL -> R.string.spot_school }

/** Wörter, unter denen die Suche den Ort außer seinem Namen findet, durch Leerzeichen getrennt. */
val Spot.words: Int
    get() = when (this) { Spot.HOME -> R.string.spot_home_words; Spot.WORK -> R.string.spot_work_words; Spot.SCHOOL -> R.string.spot_school_words }

val Spot.icon: Int
    get() = when (this) { Spot.HOME -> R.drawable.ic_home; Spot.WORK -> R.drawable.ic_work; Spot.SCHOOL -> R.drawable.ic_school }

/** Welche gemerkten Orte die Eingabe meint: ab drei Buchstaben der Anfang eines Worts in [names]. */
fun matchSpots(q: String, names: Map<Spot, String>): List<Spot> {
    val typed = q.trim().lowercase()
    if (typed.length < 3) return emptyList()
    return names.filterValues { n -> n.lowercase().split(' ').any { it.startsWith(typed) } || n.lowercase().startsWith(typed) }.keys.toList()
}

/** Festlegen, ändern oder löschen. */
@Composable
fun SpotDialog(spot: Spot, set: Boolean, bySearch: () -> Unit, byMap: () -> Unit, delete: () -> Unit, close: () -> Unit) {
    AlertDialog(
        onDismissRequest = close,
        title = { Text(stringResource(spot.label)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                PlainButton(bySearch, Modifier.fillMaxWidth(), filled = true) { Text(stringResource(R.string.spot_by_search)) }
                PlainButton(byMap, Modifier.fillMaxWidth(), filled = true) { Text(stringResource(R.string.spot_by_map)) }
                if (set) PlainButton(delete, Modifier.fillMaxWidth(), danger = true) { Text(stringResource(R.string.delete)) }
            }
        },
        confirmButton = { TextButton(close) { Text(stringResource(R.string.cancel)) } },
    )
}
