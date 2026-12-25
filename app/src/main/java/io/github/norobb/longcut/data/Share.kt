package io.github.norobb.longcut.data

import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.RoutePoi
import io.github.norobb.longcut.map.cut
import io.github.norobb.longcut.map.meters
import io.github.norobb.longcut.map.running
import java.util.Locale
import kotlin.math.roundToInt

/** So viel wird an Start bzw. Ziel abgeschnitten. */
const val TRIM_M = 200.0

/** Darunter bliebe nach dem Kürzen kaum ein Weg übrig. */
fun canTrim(line: List<LatLon>) = line.size > 1 && running(line).last() >= 2 * TRIM_M + 100

/** Beim Rundweg verrät das eine Ende das andere. */
fun isLoop(line: List<LatLon>) = line.size > 1 && meters(line.first(), line.last()) < TRIM_M

/** Sichtbarer Abschnitt in Metern nach dem Kürzen. */
private fun window(line: List<LatLon>, hideStart: Boolean, hideEnd: Boolean): Pair<Double, Double> {
    val len = running(line).lastOrNull() ?: 0.0
    if (!canTrim(line)) return 0.0 to len
    val loop = isLoop(line) && (hideStart || hideEnd)
    return (if (hideStart || loop) TRIM_M else 0.0) to (if (hideEnd || loop) len - TRIM_M else len)
}

fun trim(line: List<LatLon>, hideStart: Boolean, hideEnd: Boolean): List<LatLon> {
    val at = running(line)
    val (a, b) = window(line, hideStart, hideEnd)
    return if (a == 0.0 && b == at.lastOrNull()) line else cut(line, at, a, b)
}

/** Höhepunkte, die nicht im abgeschnittenen Teil liegen. */
fun visiblePois(route: Route, hideStart: Boolean, hideEnd: Boolean): List<RoutePoi> {
    val (a, b) = window(route.line, hideStart, hideEnd)
    return route.pois.filter { it.name.isNotBlank() && it.m in a..b }
}

private fun xml(s: String) = buildString {
    for (c in s) when (c) {
        '&' -> append("&amp;")
        '<' -> append("&lt;")
        '>' -> append("&gt;")
        '"' -> append("&quot;")
        '\'' -> append("&apos;")
        // Steuerzeichen sind in XML 1.0 verboten.
        else -> if (c >= ' ' || c == '\t' || c == '\n') append(c)
    }
}

private fun at(p: LatLon) = String.format(Locale.ROOT, "lat=\"%.6f\" lon=\"%.6f\"", p[0], p[1])

/** GPX 1.1 ohne Zeiten: Wegpunkte, dann ein Track. */
fun gpx(name: String, line: List<LatLon>, pois: List<RoutePoi>): String = buildString {
    append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
    append("<gpx version=\"1.1\" creator=\"Longcut\" xmlns=\"http://www.topografix.com/GPX/1/1\">\n")
    pois.forEach { append("  <wpt ${at(it.at)}><name>${xml(it.name)}</name></wpt>\n") }
    append("  <trk><name>${xml(name)}</name><trkseg>\n")
    line.forEach { append("    <trkpt ${at(it)}/>\n") }
    append("  </trkseg></trk>\n</gpx>\n")
}

private const val URL64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

/** Polyline-Verfahren mit 5 Nachkommastellen, je 5 Bit plus Folgebit als URL-sicheres Zeichen. */
fun encodeLine(line: List<LatLon>): String = buildString {
    val last = intArrayOf(0, 0)
    for (p in line) for (k in 0..1) {
        val v = (p[k] * 1e5).roundToInt()
        val d = v - last[k]
        last[k] = v
        var z = (d shl 1) xor (d shr 31)
        while (z >= 32) {
            append(URL64[32 or (z and 31)])
            z = z ushr 5
        }
        append(URL64[z])
    }
}

/** Null bei fremden Zeichen oder abgeschnittener Eingabe. */
fun decodeLine(s: String): List<LatLon>? {
    val out = mutableListOf<LatLon>()
    val last = intArrayOf(0, 0)
    var k = 0
    var z = 0
    var shift = 0
    for (c in s) {
        val v = URL64.indexOf(c)
        if (v < 0 || shift > 25) return null
        z = z or ((v and 31) shl shift)
        if (v >= 32) {
            shift += 5
            continue
        }
        last[k] += (z ushr 1) xor -(z and 1)
        if (k == 1) out += listOf(last[0] / 1e5, last[1] / 1e5)
        k = 1 - k
        z = 0
        shift = 0
    }
    return out.takeIf { k == 0 && shift == 0 }
}

/** Die Strecke steht im Fragment und erreicht den Server deshalb nie. */
fun shareLink(server: String, profile: Profile, line: List<LatLon>) =
    "${server.trimEnd('/')}/r#1.${profile.name.lowercase(Locale.ROOT)}.${encodeLine(line)}"
