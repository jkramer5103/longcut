package io.github.norobb.longcut.gallery

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import io.github.norobb.longcut.core.Fake
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.data.Walk
import io.github.norobb.longcut.data.mapFiles
import io.github.norobb.longcut.ui.walk.ArriveContent
import io.github.norobb.longcut.ui.walk.ShareContent
import io.github.norobb.longcut.ui.walk.ShareSheet
import io.github.norobb.longcut.ui.walk.WalkContent
import io.github.norobb.longcut.ui.walk.WalksContent

private const val DAY = 86_400_000L
private const val T = 1_798_210_000_000L

private fun walk(key: String, to: String, daysAgo: Int, liked: Boolean? = null, share: Double = 1.0): Walk {
    val r = Fake.ROUTES.getValue(key)
    val id = T - daysAgo * DAY
    return Walk(id, id + (r.durS * share * 1000).toLong(), Profile.FOOT, to, r, r.lenM * share, share == 1.0, liked)
}

@Composable
private fun Arrive(start: Walk) {
    var w by remember { mutableStateOf(start) }
    ArriveContent(w, onRate = { w = w.copy(liked = it) }, onClose = {})
}

@Composable
private fun Detail(w: Walk) {
    val ctx = LocalContext.current
    WalkContent(w, remember { mapFiles(ctx, Fake.METAS) }, {}, {}, {}, {})
}

private val beach get() = walk("scenic", "Platja de la Marineta Cassiana", 0)

val walkShots: Shots = mapOf(
    "walk-arrive" to { Arrive(beach) },
    "walk-arrive-liked" to { Arrive(beach.copy(liked = true)) },
    "walk-arrive-ended" to { Arrive(walk("scenic", "Castell de Dénia", 0, share = 0.4)) },
    "walk-list" to {
        WalksContent(listOf(beach.copy(liked = true), walk("round", "", 2), walk("balanced", "Castell de Dénia", 9, false), walk("direct", "Estació de Dénia", 40, share = 0.5)), {}, {})
    },
    "walk-empty" to { WalksContent(emptyList(), {}, {}) },
    "walk-loading" to { WalksContent(null, {}, {}) },
    "walk-detail" to { Detail(beach.copy(liked = true)) },
    "walk-share" to { Surface { Box(Modifier.safeDrawingPadding()) { ShareContent(Fake.ROUTES.getValue("scenic").line, true, true, true, { _, _ -> }, {}, {}) } } },
    "walk-share-loop" to { Surface { Box(Modifier.safeDrawingPadding()) { ShareContent(Fake.ROUTES.getValue("round").line, false, false, false, { _, _ -> }, {}, {}) } } },
    "walk-share-short" to { Surface { Box(Modifier.safeDrawingPadding()) { ShareContent(Fake.ROUTES.getValue("direct").line.take(8), true, true, false, { _, _ -> }, {}, {}) } } },
    "walk-share-sheet" to { MapBackdrop { ShareSheet(Fake.ROUTES.getValue("scenic"), "Castell de Dénia", {}, hide = true) } },
)
