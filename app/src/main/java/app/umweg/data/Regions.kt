package app.umweg.data

import android.content.Context
import app.umweg.core.Meta
import app.umweg.map.MapFiles
import java.io.File

/** Liegt unter `filesDir/regions/<id>/`. */
fun regionRoot(ctx: Context) = File(ctx.filesDir, "regions").apply { mkdirs() }

/** Kartendateien tragen ihr Datum im Namen, weil MapLibre eine ausgetauschte Datei am selben Pfad nicht neu liest. */
fun mapFiles(ctx: Context, metas: List<Meta>): List<MapFiles> = metas.mapNotNull { m ->
    val files = File(regionRoot(ctx), m.id).listFiles().orEmpty().sortedByDescending { it.name }
    fun find(prefix: String) = files.firstOrNull { it.name.startsWith(prefix) && it.extension == "pmtiles" }?.path
    find("map-")?.let { MapFiles(m.id, it, find("relief-")) }
}
