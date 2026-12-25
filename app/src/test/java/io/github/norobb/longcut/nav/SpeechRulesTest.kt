package io.github.norobb.longcut.nav

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SpeechRulesTest {
    private fun input(
        mode: TravelMode = TravelMode.BICYCLE,
        road: RoadType = RoadType.RESIDENTIAL,
        speed: Double = 36.0,
        distance: Double = 100.0,
        name: String? = null,
        exit: String? = null,
        destination: String? = null,
    ) = SpeechInput(mode, road, true, speed, distance, Maneuver.LEFT, name, exit, destination)

    @Test fun stageThresholdsIncludeExactBoundaries() {
        assertEquals(SpeechStage.EARLY, planSpeech(input(distance = 250.0)).stage)
        assertEquals(SpeechStage.BEFORE, planSpeech(input(distance = 60.0)).stage)
        assertEquals(SpeechStage.NOW, planSpeech(input(distance = 20.0)).stage)
        assertEquals(null, planSpeech(input(distance = 250.01)).stage)
        assertEquals(null, planSpeech(input(distance = -0.01)).stage)
    }

    @Test fun fasterTravelMovesAllThresholdsFartherOut() {
        assertEquals(SpeechStage.EARLY, planSpeech(input(speed = 72.0, distance = 400.0)).stage)
        assertEquals(null, planSpeech(input(speed = 36.0, distance = 400.0)).stage)
    }

    @Test fun motorwayUsesExitNumberOrFallsBackToSignDestination() {
        val numbered = planSpeech(input(road = RoadType.MOTORWAY, distance = 20.0, exit = "12", destination = "Harbor"))
        assertEquals(listOf(SpeechPart(SpeechPartType.EXIT_NUMBER, "12")), numbered.parts)
        val signed = planSpeech(input(road = RoadType.MOTORWAY, distance = 20.0, destination = "Harbor"))
        assertEquals(listOf(SpeechPart(SpeechPartType.DESTINATION, "Harbor")), signed.parts)
        assertFalse(planSpeech(input(road = RoadType.MOTORWAY, distance = 20.0)).shouldSpeak)
    }

    @Test fun urbanCarSaysStreetNameOnlyShortlyBefore() {
        val early = planSpeech(input(mode = TravelMode.CAR, distance = 100.0, name = "Oak Street"))
        val before = planSpeech(input(mode = TravelMode.CAR, distance = 60.0, name = "Oak Street"))
        val now = planSpeech(input(mode = TravelMode.CAR, distance = 20.0, name = "Oak Street"))
        assertEquals(1, early.parts.size)
        assertEquals(listOf(SpeechPart(SpeechPartType.MANEUVER, "LEFT"), SpeechPart(SpeechPartType.STREET_NAME, "Oak Street")), before.parts)
        assertEquals(1, now.parts.size)
        assertFalse(planSpeech(input(mode = TravelMode.CAR, distance = 60.0, name = "Oak Street").copy(inTown = false)).parts.any { it.type == SpeechPartType.STREET_NAME })
    }

    @Test fun footNamesOnlyDisambiguateCrossings() {
        val ordinary = planSpeech(input(mode = TravelMode.FOOT, distance = 20.0, name = "Oak Street"))
        val ambiguous = planSpeech(input(mode = TravelMode.FOOT, distance = 20.0, name = "Oak Street").copy(ambiguousIntersection = true))
        assertEquals(1, ordinary.parts.size)
        assertEquals(SpeechPart(SpeechPartType.STREET_NAME, "Oak Street"), ambiguous.parts.last())
        assertFalse(planSpeech(input(mode = TravelMode.FOOT, distance = 20.0, name = "Oak Street").copy(ambiguousIntersection = true, spokenStages = setOf(SpeechStage.NOW))).shouldSpeak)
    }

    @Test fun twoCloseManeuversShareOneDecisionAndDistantOneDoesNot() {
        val close = planSpeech(input(distance = 60.0).copy(nextManeuver = Maneuver.RIGHT, nextManeuverDistanceMeters = 80.0))
        assertEquals(listOf("LEFT", "RIGHT"), close.parts.filter { it.type == SpeechPartType.MANEUVER }.map { it.value })
        val distant = planSpeech(input(distance = 60.0).copy(nextManeuver = Maneuver.RIGHT, nextManeuverDistanceMeters = 80.01))
        assertEquals(1, distant.parts.size)
    }

    @Test fun alreadySpokenStageNeverRepeatsAndMissingValuesAreNotInvented() {
        val repeated = planSpeech(input(distance = 60.0).copy(spokenStages = setOf(SpeechStage.BEFORE)))
        assertFalse(repeated.shouldSpeak)
        assertTrue(repeated.parts.isEmpty())
        val missing = planSpeech(input(mode = TravelMode.CAR, distance = 60.0, name = "   "))
        assertEquals(listOf(SpeechPart(SpeechPartType.MANEUVER, "LEFT")), missing.parts)
    }

    @Test fun zeroSpeedUsesMinimumThresholdsAndZeroDistanceIsNow() {
        assertEquals(SpeechStage.EARLY, planSpeech(input(speed = 0.0, distance = 30.0)).stage)
        assertEquals(SpeechStage.BEFORE, planSpeech(input(speed = 0.0, distance = 9.0)).stage)
        assertEquals(SpeechStage.NOW, planSpeech(input(speed = 0.0, distance = 8.0)).stage)
    }
}
