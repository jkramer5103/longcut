package app.umweg

import android.app.Application
import app.umweg.core.Core
import app.umweg.data.Store
import app.umweg.data.regionRoot
import org.maplibre.android.MapLibre

class App : Application() {
    val store by lazy { Store(this) }
    /** Einmal je Prozess: Oberfläche und Führungsdienst teilen sich den Kern. */
    val core by lazy { Core(regionRoot(this)) }

    val regionLoader by lazy { app.umweg.data.RegionLoader(regionRoot(this), BuildConfig.SERVER) { core.reload() } }

    override fun onCreate() {
        super.onCreate()
        MapLibre.getInstance(this)
    }
}
