package io.github.norobb.longcut.data

import io.github.norobb.longcut.core.Feat
import io.github.norobb.longcut.core.Route

/** Kürzere Wege sagen zu wenig über den Geschmack aus. */
const val LEARN_MIN_M = 300.0
private const val MAX_STEP = 0.08f
private const val LIMIT = 0.5f

// shortcut: geschätzte Neutralwerte statt gemessener Mittel je Region; ersetzen, sobald der Packer Mittelwerte liefert.
/** Anwesenheitsmerkmale sind meist nahe 0; Ruhe und Straßenschlucht sind um die Mitte skaliert. */
private val NEUTRAL = FloatArray(Feat.COUNT) { if (it == Feat.QUIET || it == Feat.CANYON) 0.5f else 0.25f }

/** Gewichte nach der Antwort zu [walk]; ohne Antwort unverändert. */
fun learn(learned: List<Float>, walk: Walk): List<Float> = shift(learned, walk, 1f)

/** Nimmt die bisherige Antwort zu [walk] wieder zurück, bevor eine neue gelernt wird. */
fun forget(learned: List<Float>, walk: Walk): List<Float> = shift(learned, walk, -1f)

private fun shift(learned: List<Float>, walk: Walk, dir: Float): List<Float> {
    val liked = walk.liked ?: return learned
    if (walk.shared || walk.walkedM < LEARN_MIN_M) return learned
    val mean = walkedFeatures(walk.route, if (walk.arrived) Double.MAX_VALUE else walk.walkedM) ?: return learned
    val sign = if (liked) dir else -dir
    return List(Feat.COUNT) { f ->
        // Hässliches wird nie belohnt, auch wenn der Weg insgesamt gefallen hat.
        val step = if (f == Feat.UGLY && liked) 0f else ((mean[f] - NEUTRAL[f]) * 0.2f).coerceIn(0f, MAX_STEP)
        (learned[f] + sign * step).coerceIn(-LIMIT, if (f == Feat.UGLY) 0f else LIMIT)
    }
}

/** Zeitgewichtetes Mittel 0..1 je Merkmal über die ersten [upToM] Meter. */
private fun walkedFeatures(route: Route, upToM: Double): FloatArray? {
    val sum = FloatArray(Feat.COUNT)
    var time = 0.0
    var left = upToM
    for (s in route.segs) {
        if (left <= 0) break
        val t = if (s.lenM > left) s.durS * left / s.lenM else s.durS
        left -= s.lenM
        for (f in 0 until Feat.COUNT) sum[f] += (s.f.getOrElse(f) { 0 } / 255.0 * t).toFloat()
        time += t
    }
    if (time <= 0) return null
    return FloatArray(Feat.COUNT) { (sum[it] / time).toFloat() }
}
