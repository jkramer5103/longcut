package io.github.norobb.longcut.nav

import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.NavEvent
import io.github.norobb.longcut.core.NavState
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.Seg
import io.github.norobb.longcut.core.Turn
import io.github.norobb.longcut.data.Session
import io.github.norobb.longcut.map.meters
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.roundToInt

private const val RESUME_MS = 6 * 3_600_000L
const val REROUTE_MS = 15_000L
const val NO_GPS_MS = 15_000L

/** Zuletzt gelaufen, nicht nur gestartet: eine lange Tour bleibt fortsetzbar. */
fun lastActive(s: Session) = maxOf(s.started, s.state?.lastT ?: 0)

fun expired(s: Session, now: Long) = now - lastActive(s) > RESUME_MS

/** Rundwege werden nie neu gerechnet: das Ziel wäre der Start und die Runde weg. */
fun mayReroute(kind: Kind, offRoute: Boolean, running: Boolean, now: Long, last: Long) =
    kind != Kind.ROUND && offRoute && !running && now - last >= REROUTE_MS

/** Zustand für die neue Route: Gelaufenes und Tempo bleiben, Position und Ansagen beginnen neu. */
fun carried(old: NavState?) = old?.copy(m = 0.0, offSince = null, saidStep = 0, saidStage = 0, saidPoi = 0, arrived = false)

/** Reihenfolge der Ansagen; nach der Ankunft ist alles andere egal. */
fun ordered(events: List<NavEvent>): List<NavEvent> =
    if (NavEvent.Arrived in events) listOf(NavEvent.Arrived)
    else events.sortedBy {
        when (it) {
            NavEvent.Arrived -> 0
            NavEvent.OffRoute -> 1
            is NavEvent.TurnAhead -> if (it.stage >= 2) 2 else 4
            NavEvent.BackOnRoute -> 3
            is NavEvent.PoiAhead -> 5
            NavEvent.WeakGps -> 6
        }
    }

/** Vibrationsmuster (Pause, An, Pause, …), in der Hosentasche unterscheidbar. */
enum class Buzz(vararg val ms: Long) {
    LEFT(0, 90, 120, 90),
    RIGHT(0, 450),
    ALERT(0, 180, 90, 180, 90, 180),
    ARRIVE(0, 70, 80, 70, 80, 600),
    TICK(0, 40),
}

fun buzz(turn: Turn) = when (turn) {
    Turn.SLIGHT_LEFT, Turn.LEFT, Turn.SHARP_LEFT -> Buzz.LEFT
    Turn.SLIGHT_RIGHT, Turn.RIGHT, Turn.SHARP_RIGHT -> Buzz.RIGHT
    Turn.U_TURN, Turn.STEPS_UP, Turn.STEPS_DOWN, Turn.PUSH, Turn.FERRY -> Buzz.ALERT
    Turn.DEPART, Turn.STRAIGHT, Turn.RIDE, Turn.ROUNDABOUT, Turn.ARRIVE -> Buzz.TICK
}

/** Gerundet, wie man es sagen würde: bis 200 m auf Zehner, darüber auf Fünfziger. */
fun spokenMeters(m: Double): Int =
    if (m < 200) (m / 10).roundToInt().coerceAtLeast(1) * 10 else (m / 50).roundToInt() * 50

/** Richtung von a nach b in Grad, 0 = Norden. */
fun heading(a: LatLon, b: LatLon) =
    (Math.toDegrees(atan2((b[1] - a[1]) * cos(Math.toRadians(a[0])), b[0] - a[0])) + 360) % 360

/** Winkel zum nächsten Punkt der Linie, bezogen auf die Blickrichtung: 0 = voraus, 90 = rechts. */
fun wayBack(line: List<LatLon>, at: LatLon, looking: Double): Double {
    // shortcut: nächster Stützpunkt statt Lot auf die Strecke; reicht, solange die Linie dicht ist.
    val near = line.minByOrNull { meters(at, it) } ?: return 0.0
    return (heading(at, near) - looking + 360) % 360
}

/** Wegstück, auf dem man `m` Meter nach dem Start steht. */
fun segAt(route: Route, m: Double): Seg? {
    var end = 0.0
    return route.segs.firstOrNull { end += it.lenM; end > m } ?: route.segs.lastOrNull()
}
