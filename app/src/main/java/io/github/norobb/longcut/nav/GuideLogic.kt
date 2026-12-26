package io.github.norobb.longcut.nav

import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.NavEvent
import io.github.norobb.longcut.core.NavState
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.Seg
import io.github.norobb.longcut.core.Turn
import io.github.norobb.longcut.core.Why
import io.github.norobb.longcut.data.Session
import io.github.norobb.longcut.map.cut
import io.github.norobb.longcut.map.meters
import io.github.norobb.longcut.map.running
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

fun tooLong(newS: Double, leftS: Double?) = leftS != null && newS > leftS * 1.3 + 180

/** Zustand für die neue Route: Gelaufenes und Tempo bleiben, Position und Ansagen beginnen neu. */
fun carried(old: NavState?) =
    // Ohne `markM = 0` zählte der Kern die alte Strecke ein zweites Mal als gelaufen.
    old?.copy(m = 0.0, markM = 0.0, peakM = 0.0, offSince = null, saidStep = 0, saidStage = 0, saidPoi = 0, arrived = false)

private const val JUMP_SLACK_M = 100.0

/** Schneller, in m/s, ist man mit dieser Art nicht, solange das GPS nicht selbst mehr Tempo misst (Fähre). */
private fun fastest(p: Profile) = when (p) { Profile.FOOT -> 6.0; Profile.BIKE -> 17.0; Profile.SCOOTER -> 10.0; Profile.CAR -> 70.0 }

/** Zuwachs an gelaufener Strecke, der in der Zeit seit der letzten Marke nicht zu schaffen war; sonst 0. */
fun jumped(profile: Profile, old: NavState?, new: NavState, speed: Double?): Double {
    val gained = new.walkedM - (old?.walkedM ?: 0.0)
    val seconds = ((new.markT - (old?.markT ?: new.markT)) / 1000.0).coerceAtLeast(0.0)
    val limit = maxOf(fastest(profile), (speed?.takeIf { it in 0.0..90.0 } ?: 0.0) * 1.5)
    return if (gained > limit * seconds + JUMP_SLACK_M) gained else 0.0
}

/** Metres of the joined way that lie behind: what was walked before a new route, plus the progress on this one. */
fun passed(s: Session) = (s.done?.lenM ?: 0.0) + (s.state?.peakM ?: 0.0)

/** Die ersten `upTo` Meter einer Route. */
fun head(route: Route, upTo: Double): Route {
    val at = running(route.line)
    val len = upTo.coerceIn(0.0, at.lastOrNull() ?: 0.0)
    val line = cut(route.line, at, 0.0, len)
    var start = 0.0
    val segs = route.segs.mapNotNull { s ->
        val left = len - start
        start += s.lenM
        if (left <= 0 || line.isEmpty()) null
        else if (left >= s.lenM) s.copy(i = minOf(s.i, line.lastIndex))
        else s.copy(i = minOf(s.i, line.lastIndex), lenM = left, durS = s.durS * left / s.lenM)
    }
    // shortcut: Höhenmeter und Gründe anteilig; genau ginge es nur im Kern.
    val part = if (route.lenM > 0) (len / route.lenM).coerceAtMost(1.0) else 0.0
    return route.copy(
        line = line, segs = segs, lenM = len, durS = segs.sumOf { it.durS }, upM = route.upM * part, downM = route.downM * part,
        why = route.why.map { it.copy(m = it.m * part) }, pois = route.pois.filter { it.m <= len }, steps = emptyList(),
    )
}

/** Hängt die neue Route an das schon Gelaufene. */
fun joined(done: Route?, next: Route): Route {
    if (done == null || done.line.isEmpty()) return next
    val time = done.durS + next.durS
    return next.copy(
        line = done.line + next.line,
        segs = done.segs + next.segs.map { it.copy(i = it.i + done.line.size) },
        lenM = done.lenM + next.lenM,
        durS = time,
        upM = done.upM + next.upM,
        downM = done.downM + next.downM,
        beauty = if (time > 0) (done.beauty * done.durS + next.beauty * next.durS) / time else next.beauty,
        why = (done.why + next.why).groupBy { it.k }.map { (k, w) -> Why(k, w.sumOf { it.m }) }.sortedByDescending { it.m },
        pois = done.pois + next.pois.map { it.copy(m = it.m + done.lenM) },
        warn = (done.warn + next.warn).distinct(),
        steps = next.steps,
    )
}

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
