package io.github.norobb.longcut.map

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.log2

/**
 * `slow` und `fast` sind die Zoomstufen im Stehen und bei `top` m/s. `near` ist der kürzeste Abstand,
 * ab dem die Kamera auf eine Abbiegung schaut; `turn` die Richtungsänderung, unter der die Karte nicht dreht.
 */
enum class Travel(val slow: Double, val fast: Double, val top: Double, val tilt: Double, val near: Double, val turn: Double) {
    FOOT(17.4, 17.4, 2.0, 30.0, 25.0, 15.0),
    WHEELS(17.4, 16.4, 8.0, 45.0, 45.0, 7.0),
    CAR(17.0, 15.0, 30.0, 55.0, 90.0, 4.0),
}

/** `zooms` false: leave the zoom as it is, it is the driver's. */
data class Shot(val zoom: Double, val tilt: Double, val bearing: Double, val overview: Boolean, val zooms: Boolean = true)

/** So viele Sekunden vor der Abbiegung wechselt die Kamera in die Draufsicht. */
private const val LEAD_S = 9.0
private const val STANDING = 0.7
/** Meter je dp bei Zoom 0 am Äquator, MapLibre mit 512er-Kacheln. */
private const val METERS_PER_DP = 78_271.5

/** Kamera beim Mitführen. Behält Tempo, Blick und Zustand, damit GPS-Rauschen nichts zittern lässt. */
class FollowLogic {
    private var speed = 0.0
    private var last: Shot? = null
    private var step = -1
    /** Abstand, bei dem die Draufsicht begann; 0 = normale Fahrt. */
    private var since = 0.0

    /**
     * `turnM` ist der Weg bis zur Abbiegung `step`, null ohne eine, auf die man schauen müsste.
     * `aheadDp` ist die freie Höhe über der eigenen Position.
     */
    fun next(
        travel: Travel, rawSpeed: Double?, heading: Double, turnM: Double?, step: Int, aheadDp: Double, lat: Double,
        tilted: Boolean = true, headingUp: Boolean = true, autoZoom: Boolean = true,
    ): Shot {
        // Looking at a turn from above is a zoom of its own.
        @Suppress("NAME_SHADOWING") val turnM = turnM.takeIf { autoZoom }
        speed += ((rawSpeed ?: 0.0) - speed) * if (last == null) 1.0 else 0.3
        val window = maxOf(speed * LEAD_S, travel.near)
        if (step != this.step || turnM == null) since = 0.0
        this.step = step
        // Einmal oben, bleibt sie dort: beim Bremsen schrumpft das Fenster, und am Rand springt die Entfernung.
        if (turnM != null) since = if (since > 0) since.takeIf { turnM <= it * 1.5 } ?: 0.0 else turnM.coerceAtLeast(travel.near).takeIf { turnM <= window } ?: 0.0
        val top = since > 0

        val normal = travel.slow + (travel.fast - travel.slow) * (speed / travel.top).coerceIn(0.0, 1.0)
        var zoom = normal
        if (top && aheadDp > 0) {
            val meters = turnM!!.coerceAtLeast(travel.near) * 1.25
            zoom = log2(METERS_PER_DP * cos(Math.toRadians(lat)) * aheadDp / meters).coerceIn(normal - 1, 18.0)
        }
        val old = last
        if (old != null && old.overview == top) {
            // Auf dem Weg zur Abbiegung nur näher heran, sonst pumpt das Bild.
            if (top) zoom = maxOf(zoom, old.zoom)
            if (abs(zoom - old.zoom) < 0.2) zoom = old.zoom
        }
        val turned = old == null || (speed >= STANDING && abs((heading - old.bearing + 540) % 360 - 180) >= travel.turn)
        val bearing = if (!headingUp) 0.0 else if (turned) heading else old!!.bearing
        return Shot(zoom, if (top || !tilted) 0.0 else travel.tilt, bearing, top, autoZoom || old == null).also { last = it }
    }
}
