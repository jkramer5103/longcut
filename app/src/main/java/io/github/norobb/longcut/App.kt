package io.github.norobb.longcut

import android.app.Application
import io.github.norobb.longcut.core.Core
import io.github.norobb.longcut.data.Store
import io.github.norobb.longcut.data.regionRoot
import io.github.norobb.longcut.data.KeyVault
import io.github.norobb.longcut.data.keepCrashes
import io.github.norobb.longcut.live.AutobahnSource
import io.github.norobb.longcut.live.DgtSource
import io.github.norobb.longcut.live.LiveRepository
import io.github.norobb.longcut.live.NdwSource
import io.github.norobb.longcut.live.NycSpeedSource
import io.github.norobb.longcut.live.TomTomSource
import java.io.File
import org.maplibre.android.MapLibre

const val TOMTOM_FILE = "tomtom.bin"

class App : Application() {
    val store by lazy { Store(this) }
    /** Einmal je Prozess: Oberfläche und Führungsdienst teilen sich den Kern. */
    val core by lazy { Core(regionRoot(this)) }

    val regionLoader by lazy { io.github.norobb.longcut.data.RegionLoader(regionRoot(this)) { core.reload() } }

    val updater by lazy { Updater(this) }

    /** Autobahnen der geplanten oder laufenden Fahrt; mehr fragt die Autobahn GmbH nicht ab. */
    var motorways = emptyList<String>()

    /** Planung und Führung teilen sich Meldungen und Zwischenspeicher. Der TomTom-Schlüssel wird je Abruf gelesen. */
    val live by lazy {
        LiveRepository(
            listOf(
                AutobahnSource({ motorways }), DgtSource(), NdwSource(), NycSpeedSource(),
                TomTomSource({ KeyVault(File(filesDir, TOMTOM_FILE)).loadText().orEmpty() }),
            ),
        )
    }

    override fun onCreate() {
        super.onCreate()
        keepCrashes(filesDir)
        // Auch Auto und Widget zeigen Entfernungen: die gewählten Einheiten gelten ab dem Start.
        store
        MapLibre.getInstance(this)
    }
}
