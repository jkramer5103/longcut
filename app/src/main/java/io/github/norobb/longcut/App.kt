package io.github.norobb.longcut

import android.app.Application
import io.github.norobb.longcut.core.Core
import io.github.norobb.longcut.data.Store
import io.github.norobb.longcut.data.regionRoot
import org.maplibre.android.MapLibre

class App : Application() {
    val store by lazy { Store(this) }
    /** Einmal je Prozess: Oberfläche und Führungsdienst teilen sich den Kern. */
    val core by lazy { Core(regionRoot(this)) }

    val regionLoader by lazy { io.github.norobb.longcut.data.RegionLoader(regionRoot(this), BuildConfig.SERVER) { core.reload() } }

    override fun onCreate() {
        super.onCreate()
        MapLibre.getInstance(this)
    }
}
