package app.umweg

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import app.umweg.map.*
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val lat = intent.getStringExtra("lat")?.toDouble() ?: 38.8409
        val lon = intent.getStringExtra("lon")?.toDouble() ?: 0.1059
        val z = intent.getStringExtra("z")?.toDouble() ?: 13.0
        setContent {
            val ctx = LocalContext.current
            val s = if (isSystemInDarkTheme()) dynamicDarkColorScheme(ctx) else dynamicLightColorScheme(ctx)
            AndroidView(factory = { c ->
                MapView(c).apply {
                    onCreate(null); onStart(); onResume()
                    getMapAsync { m ->
                        val d = c.filesDir.path
                        m.cameraPosition = CameraPosition.Builder().target(LatLng(lat, lon)).zoom(z).build()
                        m.setStyle(Style.Builder().fromJson(mapStyle(mapColors(s), listOf("denia", "hamburg").map { MapFiles(it, "$d/$it-map.pmtiles", "$d/$it-relief.pmtiles") }, "de")))
                    }
                }
            })
        }
    }
}
