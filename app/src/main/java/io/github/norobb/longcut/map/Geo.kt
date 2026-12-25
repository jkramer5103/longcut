package io.github.norobb.longcut.map

import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Route
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

/** Meter; für die kurzen Abstände auf einer Route reicht die ebene Näherung. */
fun meters(a: LatLon, b: LatLon) = hypot(a[0] - b[0], (a[1] - b[1]) * cos(Math.toRadians((a[0] + b[0]) / 2))) * 111_195

/** Laufende Meter je Punkt der Linie. */
fun running(line: List<LatLon>) = DoubleArray(line.size).also { for (i in 1 until line.size) it[i] = it[i - 1] + meters(line[i - 1], line[i]) }

fun pointAt(line: List<LatLon>, at: DoubleArray, m: Double): LatLon {
    val i = at.indexOfLast { it <= m }.coerceIn(0, line.size - 2)
    val len = at[i + 1] - at[i]
    val t = if (len > 0) ((m - at[i]) / len).coerceIn(0.0, 1.0) else 0.0
    return listOf(line[i][0] + (line[i + 1][0] - line[i][0]) * t, line[i][1] + (line[i + 1][1] - line[i][1]) * t)
}

/** Teilstück zwischen zwei Metermarken. */
fun cut(line: List<LatLon>, at: DoubleArray, from: Double, to: Double): List<LatLon> {
    if (line.size < 2 || to <= from) return emptyList()
    return listOf(pointAt(line, at, from)) + line.indices.filter { at[it] > from && at[it] < to }.map(line::get) + listOf(pointAt(line, at, to))
}

/** Route auf der Karte. `from`/`to` in Metern: davor ist sie schon gegangen, danach noch nicht gezeichnet. */
data class MapRoute(val route: Route, val selected: Boolean, val from: Double = 0.0, val to: Double = Double.MAX_VALUE)

private fun coords(l: List<LatLon>) = l.joinToString(",", "[", "]") { "[${it[1]},${it[0]}]" }
private fun feature(geo: String, props: String) = """{"type":"Feature","properties":{$props},"geometry":$geo}"""
private fun collection(f: List<String>) = f.joinToString(",", """{"type":"FeatureCollection","features":[""", "]}")
private fun lineFeature(l: List<LatLon>, props: String) = if (l.size < 2) null else feature("""{"type":"LineString","coordinates":${coords(l)}}""", props)

fun routesJson(routes: List<MapRoute>): String = collection(
    routes.sortedBy { it.selected }.flatMap { r ->
        val line = r.route.line
        val at = running(line)
        val end = minOf(at.last(), r.to)
        if (!r.selected) return@flatMap listOfNotNull(lineFeature(cut(line, at, 0.0, end), """"role":"other""""))
        val main = r.route.segs.mapIndexedNotNull { n, s ->
            val a = maxOf(at[s.i], r.from)
            val b = minOf(at[r.route.segs.getOrNull(n + 1)?.i ?: line.lastIndex], end)
            lineFeature(cut(line, at, a, b), """"role":"main","b":${s.beauty}""")
        }
        main + listOfNotNull(if (r.from > 0) lineFeature(cut(line, at, 0.0, r.from), """"role":"done"""") else null)
    },
)

/** Markierung: `pin` steht mit der Spitze auf dem Punkt, `poi` liegt mittig und trägt einen Namen. */
data class Mark(val at: LatLon, val icon: String, val name: String = "", val pin: Boolean = false)

fun marksJson(marks: List<Mark>) = collection(
    marks.map {
        val name = kotlinx.serialization.json.JsonPrimitive(it.name).toString()
        feature("""{"type":"Point","coordinates":[${it.at[1]},${it.at[0]}]}""", """"role":"${if (it.pin) "pin" else "poi"}","icon":"${it.icon}","name":$name""")
    },
)

data class Me(val at: LatLon, val acc: Double, val bearing: Double?)

fun meJson(me: Me?): String {
    if (me == null) return collection(emptyList())
    val (lat, lon) = me.at
    val ring = (0..40).map { val a = it * Math.PI / 20; listOf(lat + me.acc * cos(a) / 111_195, lon + me.acc * sin(a) / (111_195 * cos(Math.toRadians(lat)))) }
    return collection(
        listOfNotNull(
            if (me.acc > 12) feature("""{"type":"Polygon","coordinates":[${coords(ring)}]}""", "") else null,
            feature("""{"type":"Point","coordinates":[$lon,$lat]}""", """"icon":"${if (me.bearing == null) "me" else "me-dir"}","bearing":${me.bearing ?: 0.0}"""),
        ),
    )
}
