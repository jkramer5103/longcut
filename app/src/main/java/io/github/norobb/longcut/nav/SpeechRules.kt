package io.github.norobb.longcut.nav

import io.github.norobb.longcut.core.NavEvent
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Step
import io.github.norobb.longcut.core.Turn

/** Was eine Abbiegeansage nennt. Wann sie kommt, entscheidet der Kern. */
data class Wording(
    /** Nur auf der Autobahn: die Ausfahrtnummer ersetzt die ganze Anweisung. */
    val exit: String? = null,
    /** Straßenname oder, bei namenlosen Wegen, die Wegart anhängen. */
    val onto: Boolean = false,
    /** Folgt so dicht, dass es in dieselbe Ansage gehört. */
    val then: Step? = null,
)

/** `format::Class::Motorway`. */
private const val MOTORWAY = 17
/** Klassen, in denen ein Auto Straßennamen braucht: Fußgängerzone bis Hauptstraße, ohne Landstraßen. */
private val TOWN = setOf(2, 6, 7, 8, 10, 11, 12)
/** Schneller ist man nicht mehr zwischen Häusern (60 km/h). */
private const val TOWN_SPEED = 16.7
private const val CLOSE_M = 35.0
private const val CLOSE_S = 8.0

/** Stellen, an denen „links“ oder „rechts“ allein nicht reicht. */
private val UNCLEAR = setOf(Turn.DEPART, Turn.STRAIGHT, Turn.SLIGHT_LEFT, Turn.SLIGHT_RIGHT)

/** Still said when only warnings and the arrival are wanted; cameras and closures are spoken apart from the events. */
val NavEvent.warns get() = this == NavEvent.OffRoute || this == NavEvent.WeakGps || this == NavEvent.Arrived

/** `speed` in m/s, null = unbekannt. */
fun wording(profile: Profile, steps: List<Step>, k: Int, now: Boolean, speed: Double?): Wording {
    val step = steps[k]
    val next = steps.getOrNull(k + 1)
    val then = next?.takeIf { it.turn != Turn.ARRIVE && it.m - step.m <= maxOf(CLOSE_M, (speed ?: 0.0) * CLOSE_S) }
    // `class` ist der Weg danach: wer abfährt, war davor auf der Autobahn.
    if (step.`class` == MOTORWAY || steps.getOrNull(k - 1)?.`class` == MOTORWAY) {
        return Wording(exit = step.exitRef?.trim()?.ifEmpty { null }, then = then)
    }
    val helps = when (profile) {
        Profile.CAR -> !now && step.`class` in TOWN && (speed ?: 0.0) <= TOWN_SPEED
        Profile.FOOT -> step.turn in UNCLEAR
        Profile.BIKE, Profile.SCOOTER -> false
    }
    return Wording(onto = step.name.isBlank() || helps, then = then)
}
