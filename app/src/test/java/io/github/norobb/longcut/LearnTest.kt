package io.github.norobb.longcut

import io.github.norobb.longcut.core.Feat
import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.Seg
import io.github.norobb.longcut.data.Walk
import io.github.norobb.longcut.data.forget
import io.github.norobb.longcut.data.learn
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class LearnTest {
    private val zero = List(Feat.COUNT) { 0f }

    private fun feats(vararg set: Pair<Int, Int>) = List(Feat.COUNT) { f -> set.toMap()[f] ?: 0 }
    private fun walk(liked: Boolean?, walked: Double = 1000.0, arrived: Boolean = true, vararg segs: Seg): Walk {
        val s = segs.ifEmpty { arrayOf(Seg(0, 50, 1000.0, 700.0, f = feats(Feat.SEA to 255, Feat.UGLY to 255))) }
        val r = Route(Kind.SCENIC, 700.0, 1000.0, 0.0, 0.0, 50.0, emptyList(), s.toList())
        return Walk(1, 2, Profile.FOOT, "", r, walked, arrived, liked)
    }

    @Test fun likedRaisesPresentFeaturesOnlyInSmallSteps() {
        val l = learn(zero, walk(true))
        assertEquals(0.08f, l[Feat.SEA], 1e-6f)
        assertEquals(0f, l[Feat.UGLY], 0f)
        assertEquals(0f, l[Feat.FOREST], 0f)
    }

    @Test fun dislikedLowersIncludingUgly() {
        val l = learn(zero, walk(false))
        assertEquals(-0.08f, l[Feat.SEA], 1e-6f)
        assertEquals(-0.08f, l[Feat.UGLY], 1e-6f)
    }

    @Test fun limitsHold() {
        var up = zero
        var down = zero
        repeat(20) { up = learn(up, walk(true)); down = learn(down, walk(false)) }
        assertEquals(0.5f, up[Feat.SEA], 1e-6f)
        assertEquals(-0.5f, down[Feat.SEA], 1e-6f)
        assertEquals(0f, forget(zero, walk(false))[Feat.UGLY], 0f)
    }

    @Test fun shortOrUnansweredChangesNothing() {
        assertEquals(zero, learn(zero, walk(true, walked = 299.0)))
        assertEquals(zero, learn(zero, walk(null)))
    }

    @Test fun changedAnswerCountsOnce() {
        val first = walk(true)
        val after = learn(forget(learn(zero, first), first), first.copy(liked = false))
        assertArrayEquals(learn(zero, first.copy(liked = false)).toFloatArray(), after.toFloatArray(), 1e-6f)
    }

    @Test fun abortedWalkOnlyLearnsFromWalkedSegments() {
        val segs = arrayOf(Seg(0, 50, 500.0, 300.0, f = feats(Feat.SEA to 255)), Seg(1, 50, 500.0, 300.0, f = feats(Feat.FOREST to 255)))
        val l = learn(zero, walk(true, walked = 500.0, arrived = false, segs = segs))
        assertEquals(0.08f, l[Feat.SEA], 1e-6f)
        assertEquals(0f, l[Feat.FOREST], 0f)
    }

    @Test fun timeWeighs() {
        val segs = arrayOf(Seg(0, 50, 500.0, 900.0, f = feats(Feat.SEA to 255)), Seg(1, 50, 500.0, 100.0, f = feats(Feat.FOREST to 255)))
        val l = learn(zero, walk(true, segs = segs))
        assertEquals(0.08f, l[Feat.SEA], 1e-6f)
        assertEquals(0f, l[Feat.FOREST], 0f)
    }

    /** The way to a shared route has features, the shared part none: neither says anything about taste. */
    @Test fun sharedRoutesTeachNothing() {
        assertEquals(zero, learn(zero, walk(true).copy(shared = true)))
        assertEquals(zero, learn(zero, walk(false).copy(shared = true)))
    }
}
