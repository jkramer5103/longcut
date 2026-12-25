package io.github.norobb.longcut.ui.welcome

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.RouteReq
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.Sign
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.ui.label
import io.github.norobb.longcut.ui.minutes
import io.github.norobb.longcut.ui.sign.Blaze
import io.github.norobb.longcut.ui.sign.Plate
import io.github.norobb.longcut.ui.sign.Point
import io.github.norobb.longcut.ui.sign.PostColumn

data class Example(val kind: Kind, val durS: Double, val lenM: Double)

/** Erfunden und auch so beschriftet; nur für die Übung, solange keine Region da ist. */
private val INVENTED = listOf(Example(Kind.SCENIC, 41 * 60.0, 2900.0), Example(Kind.BALANCED, 33 * 60.0, 2400.0), Example(Kind.DIRECT, 26 * 60.0, 1900.0))

/** Echte Wege zwischen zwei öffentlichen Punkten in Dénia, falls diese Region da ist; sonst null. */
internal suspend fun examples(m: AppModel): List<Example>? {
    val s = m.settings
    return try {
        m.core.route(RouteReq(listOf(38.8446, 0.1063), listOf(38.8394, 0.1102), s.profile, s.taste, System.currentTimeMillis() / 1000))
            .routes.map { Example(it.kind, it.durS, it.lenM) }.ifEmpty { null }
    } catch (_: CoreError) {
        null
    }
}

private val Kind.meaning get() = when (this) {
    Kind.SCENIC -> R.string.welcome_practice_scenic
    Kind.BALANCED -> R.string.welcome_practice_balanced
    else -> R.string.welcome_practice_direct
}

/** Einmal wählen, so wie später auf der Karte: drei Schilder am Pfosten. */
@Composable
internal fun PracticeStep(s: WelcomeState) {
    var picked by rememberSaveable { mutableStateOf<Kind?>(null) }
    val res = LocalResources.current
    val large = LocalDensity.current.fontScale > 1.3f
    Head(R.string.welcome_practice_title, R.string.welcome_practice_body)
    Text(stringResource(if (s.examples == null) R.string.welcome_practice_invented else R.string.welcome_practice_denia), style = MaterialTheme.typography.titleMedium)
    PostColumn(Modifier.selectableGroup()) {
        (s.examples ?: INVENTED).forEach { e ->
            val on = e.kind == picked
            Plate(
                Modifier.fillMaxWidth().padding(start = 14.dp).semantics { selected = on },
                point = if (on) Point.RIGHT else Point.NONE,
                color = if (on) Sign.blaze else Sign.sheetHigh,
                contentColor = if (on) Sign.onBlaze else Sign.ink,
                onClick = { picked = e.kind },
            ) {
                Blaze(e.kind, color = if (on) Sign.onBlaze else Sign.ink)
                val name = stringResource(e.kind.label)
                val facts = res.minutes(e.durS) + "\n" + res.distance(e.lenM)
                // Bei großer Schrift untereinander, sonst zerbricht der Name.
                if (large) Column(Modifier.weight(1f)) {
                    Text(name)
                    Text(facts, style = MaterialTheme.typography.titleMedium)
                } else {
                    Text(name, Modifier.weight(1f))
                    Text(facts, style = MaterialTheme.typography.titleMedium)
                }
            }
        }
    }
    Text(
        stringResource(picked?.meaning ?: R.string.welcome_practice_tap),
        Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        style = MaterialTheme.typography.bodyLarge,
    )
}
