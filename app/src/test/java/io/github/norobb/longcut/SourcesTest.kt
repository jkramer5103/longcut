package io.github.norobb.longcut

import io.github.norobb.longcut.ui.settings.License
import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

class SourcesTest {
    // Eine fehlende Datei fiele sonst erst auf, wenn jemand die Quelle antippt.
    @Test
    fun everyLicenseTextIsBundled() {
        License.entries.forEach { assertTrue(it.asset, File("src/main/assets/${it.asset}").length() > 0) }
    }
}
