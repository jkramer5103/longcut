package app.umweg

import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import app.umweg.map.*
import app.umweg.ui.routeColors
import java.io.File
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class StyleTest {
    private val files = listOf(MapFiles("denia", "/d/map.pmtiles", "/d/relief.pmtiles"), MapFiles("hamburg", "/h/map.pmtiles", null))
    private val styles = listOf(lightColorScheme() to false, darkColorScheme() to true).map { (s, dark) -> Json.parseToJsonElement(mapStyle(mapColors(s), routeColors(dark), files, "de")).jsonObject }

    @Test fun ebenenSindEindeutigUndHabenEineQuelle() = styles.forEach { s ->
        val sources = s["sources"]!!.jsonObject.keys
        val layers = s["layers"]!!.jsonArray.map { it.jsonObject }
        assertEquals(layers.size, layers.map { it["id"] }.toSet().size)
        assertTrue(layers.filter { "source" in it }.all { it["source"]!!.jsonPrimitive.content in sources })
        assertFalse("relief-hamburg" in sources)
    }

    /** Mehrere Schriften in einer Ebene sucht MapLibre als einen gemeinsamen Ordner; offline fehlt der. */
    @Test fun schriftenLiegenBei() = styles.forEach { s ->
        s["layers"]!!.jsonArray.mapNotNull { it.jsonObject["layout"]?.jsonObject?.get("text-font")?.jsonArray }.forEach {
            assertEquals(1, it.size)
            assertTrue(File("src/main/assets/fonts/${it[0].jsonPrimitive.content}/0-255.pbf").exists())
        }
    }
}
