package io.github.norobb.longcut.ui.welcome

import io.github.norobb.longcut.core.Feat

/** Ein Bildpaar aus `assets/photos.json`, auf die Merkmale reduziert ([Feat]). */
data class TastePair(val left: Set<Int>, val right: Set<Int>)

enum class Answer { LEFT, RIGHT, EITHER }

/**
 * Gewicht je Merkmal in −1..1: Mittel über alle beantworteten Paare, in denen nur eine Seite das Merkmal hat.
 * „Beide egal“ zählt als 0 mit und dämpft so eine einzelne andere Antwort.
 */
fun tasteWeights(answers: Map<TastePair, Answer>): List<Float> = List(Feat.COUNT) { f ->
    val votes = answers.mapNotNull { (pair, answer) ->
        val onLeft = f in pair.left
        if (onLeft == (f in pair.right)) null
        else when (answer) {
            Answer.EITHER -> 0f
            else -> if ((answer == Answer.LEFT) == onLeft) 1f else -1f
        }
    }
    if (votes.isEmpty()) 0f else votes.sum() / votes.size
}
