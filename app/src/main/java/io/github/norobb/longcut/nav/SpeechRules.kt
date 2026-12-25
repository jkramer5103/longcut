package io.github.norobb.longcut.nav

enum class TravelMode { FOOT, BICYCLE, SCOOTER, CAR }

enum class RoadType { MOTORWAY, TRUNK, PRIMARY, SECONDARY, RESIDENTIAL, PATH, OTHER }

enum class Maneuver { LEFT, RIGHT, SLIGHT_LEFT, SLIGHT_RIGHT, SHARP_LEFT, SHARP_RIGHT, STRAIGHT, U_TURN, ROUNDABOUT }

enum class SpeechStage { EARLY, BEFORE, NOW }

enum class SpeechPartType { MANEUVER, STREET_NAME, EXIT_NUMBER, DESTINATION }

data class SpeechPart(val type: SpeechPartType, val value: String)

data class SpeechInput(
    val mode: TravelMode,
    val roadType: RoadType,
    val inTown: Boolean,
    val speedKph: Double,
    val distanceMeters: Double,
    val maneuver: Maneuver,
    val streetName: String? = null,
    val exitNumber: String? = null,
    val signDestination: String? = null,
    val nextManeuver: Maneuver? = null,
    val nextManeuverDistanceMeters: Double? = null,
    val ambiguousIntersection: Boolean = false,
    val spokenStages: Set<SpeechStage> = emptySet(),
)

data class SpeechDecision(
    val shouldSpeak: Boolean,
    val stage: SpeechStage?,
    val parts: List<SpeechPart>,
)

/** Plant eine Ansage ohne Plattform- oder TTS-Abhängigkeit; fehlende Kartendaten bleiben leer. */
fun planSpeech(input: SpeechInput): SpeechDecision {
    if (!input.speedKph.isFinite() || !input.distanceMeters.isFinite() || input.distanceMeters < 0.0) {
        return SpeechDecision(false, null, emptyList())
    }
    val speed = input.speedKph.coerceAtLeast(0.0) / 3.6
    val distance = input.distanceMeters
    val nowLimit = maxOf(8.0, speed * 2.0)
    val beforeLimit = maxOf(nowLimit + 1.0, speed * 6.0)
    val earlyLimit = maxOf(beforeLimit + 1.0, 30.0, speed * 25.0)
    val stage = when {
        distance <= nowLimit -> SpeechStage.NOW
        distance <= beforeLimit -> SpeechStage.BEFORE
        distance <= earlyLimit -> SpeechStage.EARLY
        else -> null
    } ?: return SpeechDecision(false, null, emptyList())

    if (stage in input.spokenStages) return SpeechDecision(false, stage, emptyList())

    val parts = mutableListOf<SpeechPart>()
    if (input.roadType == RoadType.MOTORWAY) {
        clean(input.exitNumber)?.let { parts += SpeechPart(SpeechPartType.EXIT_NUMBER, it) }
            ?: clean(input.signDestination)?.let { parts += SpeechPart(SpeechPartType.DESTINATION, it) }
    } else {
        parts += SpeechPart(SpeechPartType.MANEUVER, input.maneuver.name)
        val name = clean(input.streetName)
        val includeName = when (input.mode) {
            TravelMode.CAR -> input.inTown && stage == SpeechStage.BEFORE
            TravelMode.FOOT -> input.ambiguousIntersection && stage != SpeechStage.EARLY
            TravelMode.BICYCLE, TravelMode.SCOOTER -> false
        }
        if (includeName && name != null) parts += SpeechPart(SpeechPartType.STREET_NAME, name)

        val next = input.nextManeuver
        val nextDistance = input.nextManeuverDistanceMeters
        if (next != null && nextDistance != null && nextDistance >= 0.0 && nextDistance <= maxOf(35.0, speed * 8.0)) {
            parts += SpeechPart(SpeechPartType.MANEUVER, next.name)
        }
    }

    return if (parts.isEmpty()) SpeechDecision(false, stage, emptyList())
    else SpeechDecision(true, stage, parts)
}

private fun clean(value: String?) = value?.trim()?.takeIf(String::isNotEmpty)
