package io.github.norobb.longcut.gallery

import io.github.norobb.longcut.data.Catalog
import io.github.norobb.longcut.data.Like
import io.github.norobb.longcut.data.Load
import io.github.norobb.longcut.data.LoadError
import io.github.norobb.longcut.ui.regions.RegionActions
import io.github.norobb.longcut.ui.regions.RegionRow
import io.github.norobb.longcut.ui.regions.RegionsContent
import io.github.norobb.longcut.ui.regions.RegionsState
import io.github.norobb.longcut.ui.welcome.Grant
import io.github.norobb.longcut.ui.welcome.WelcomeActions
import io.github.norobb.longcut.ui.welcome.WelcomeContent
import io.github.norobb.longcut.ui.welcome.WelcomeState

// Größen sind Platzhalter für die Galerie.
private val offered = listOf(
    RegionRow("denia", "Dénia", "2026-12-24", 180_000_000, installed = false),
    RegionRow("hamburg", "Hamburg", "2026-12-24", 410_000_000, installed = false),
)
private val mixed = listOf(
    RegionRow("denia", "Dénia", "2026-12-01", 180_000_000, installed = true, newer = true),
    RegionRow("hamburg", "Hamburg", "2026-12-24", 410_000_000, installed = false, load = Load("Hamburg", 150_000_000, 410_000_000, running = true)),
)
private val broken = listOf(
    mixed[0].copy(newer = false),
    mixed[1].copy(load = Load("Hamburg", 150_000_000, 410_000_000, running = false, error = LoadError.NET)),
)

private fun welcome(s: WelcomeState) = @androidx.compose.runtime.Composable { WelcomeContent(s, WelcomeActions()) }
private fun regions(s: RegionsState, ask: String? = null) = @androidx.compose.runtime.Composable { RegionsContent(s, RegionActions(), {}, ask) }

val welcomeShots: Shots = mapOf(
    "welcome-1" to welcome(WelcomeState()),
    "welcome-2" to welcome(WelcomeState(1, likes = setOf(Like.SEA, Like.HISTORIC, Like.VIEW))),
    "welcome-3" to welcome(WelcomeState(2, regions = RegionsState(offered))),
    "welcome-4" to welcome(WelcomeState(3, location = Grant.GRANTED)),
    "welcome-4-denied" to welcome(WelcomeState(3, location = Grant.DENIED, notifications = Grant.DENIED)),
    "region-list" to regions(RegionsState(mixed)),
    "region-error" to regions(RegionsState(broken, Catalog.OFFLINE, importError = LoadError.CORRUPT)),
    "region-idle" to regions(RegionsState()),
    "region-newer" to regions(RegionsState(listOf(offered[0].copy(needsApp = true)), Catalog.OK, importError = LoadError.NEWER)),
    "region-asking" to regions(RegionsState(catalog = Catalog.LOADING, importing = true)),
    "region-delete" to regions(RegionsState(mixed), "denia"),
)
