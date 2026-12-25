package io.github.norobb.longcut

import io.github.norobb.longcut.core.Feat
import io.github.norobb.longcut.ui.settings.learnedFeats
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

class SettingsTest {
    @Test fun learnedShowsOnlyClearTastesStrongestFirst() {
        val l = MutableList(Feat.COUNT) { 0f }
        l[Feat.VIEW] = 0.2f; l[Feat.SEA] = 0.5f; l[Feat.GREEN] = 0.09f; l[Feat.UGLY] = -0.1f; l[Feat.LIVELY] = -0.4f
        assertEquals(listOf(Feat.SEA, Feat.VIEW) to listOf(Feat.LIVELY, Feat.UGLY), learnedFeats(l))
        assertEquals(emptyList<Int>() to emptyList<Int>(), learnedFeats(List(Feat.COUNT) { 0.05f }))
    }

    /** Die App liefert eine Kopie der Lizenz mit; sie darf nicht veralten. */
    @Test fun bundledLicenseMatchesRepository() {
        assertEquals(File("../LICENSE").readText(), File("src/main/assets/licenses/MITNC-1.0.txt").readText())
    }
}
