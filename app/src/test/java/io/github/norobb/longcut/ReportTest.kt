package io.github.norobb.longcut

import io.github.norobb.longcut.data.MAX_URL
import io.github.norobb.longcut.data.ReportKind
import io.github.norobb.longcut.data.crashTrace
import io.github.norobb.longcut.data.forgetCrash
import io.github.norobb.longcut.data.issueUrl
import io.github.norobb.longcut.data.keepCrashes
import io.github.norobb.longcut.data.lastCrash
import io.github.norobb.longcut.data.reportDetails
import java.io.File
import java.net.URLDecoder
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private fun query(url: String) = url.substringAfter('?').split('&').associate { it.substringBefore('=') to URLDecoder.decode(it.substringAfter('='), "UTF-8") }

class ReportTest {
    /** The forms are the contract: every parameter must be a field id of the chosen form. */
    @Test fun parametersAreFieldsOfTheForm() {
        for (kind in ReportKind.entries) {
            val form = File("../.github/ISSUE_TEMPLATE/${kind.template}").readText()
            val q = query(issueUrl(kind, "a", "b", "c"))
            assertEquals(kind.template, q["template"])
            (q.keys - "template").forEach { assertTrue("$kind $it", Regex("""\bid: $it\b""").containsMatchIn(form)) }
        }
    }

    @Test fun textArrivesAsWritten() {
        val q = query(issueUrl(ReportKind.BUG, "1 + 1 = 2 & more?\n#ü", "Longcut 1", "at a.b(C.kt:1)"))
        assertEquals("1 + 1 = 2 & more?\n#ü", q["what"])
        assertEquals("at a.b(C.kt:1)", q["log"])
        assertNull(query(issueUrl(ReportKind.ROUTE, "x", "y", "trace"))["log"])
        assertEquals(setOf("template", "what"), query(issueUrl(ReportKind.IDEA, "x", "y", "trace")).keys)
    }

    @Test fun aLongAddressLosesTheLogBeforeTheText() {
        val log = "at a.b(C.kt:1)\n".repeat(1000)
        val url = issueUrl(ReportKind.BUG, "Ö".repeat(200), "d", log)
        assertTrue(url.length <= MAX_URL)
        assertTrue(url.length > MAX_URL - 100)
        assertEquals("Ö".repeat(200), query(url)["what"])
        assertTrue(log.startsWith(query(url)["log"]!!))
        val text = issueUrl(ReportKind.BUG, "Ö".repeat(3000), "d", log)
        assertTrue(text.length <= MAX_URL)
        assertNull(query(text)["log"])
    }

    @Test fun detailsNameNoPlaceButTheRegions() {
        assertEquals(
            "Longcut 1.1.0-ci.7 debug\nPixel 9\nAndroid 15 (API 35)\nLanguage: de-DE\nRegions: Hamburg\nRoute: foot, scenic",
            reportDetails("1.1.0-ci.7 debug", "Pixel 9", "15 (API 35)", "de-DE", listOf("Hamburg"), "foot, scenic"),
        )
        assertTrue(reportDetails("1", "m", "15", "en", emptyList(), null).endsWith("Regions: none"))
    }

    @Test fun aCrashIsKeptWithoutItsMessages() {
        val e = IllegalStateException("search for Elm Street 4", RuntimeException("at 53.5511, 9.9937"))
        val trace = crashTrace(e)
        assertTrue(trace.startsWith("java.lang.IllegalStateException\n  at io.github.norobb.longcut.ReportTest."))
        assertTrue("Caused by: java.lang.RuntimeException" in trace)
        assertFalse("Elm Street" in trace || "53.5511" in trace)

        e.stackTrace = arrayOf(StackTraceElement("a.B", "c", "r8-map-id-0f", 3), StackTraceElement("a.B", "d", "B.kt", 7))
        assertTrue(crashTrace(e).startsWith("java.lang.IllegalStateException\n  at a.B.c\n  at a.B.d(B.kt:7)\n"))

        val dir = Files.createTempDirectory("crash").toFile()
        val before = Thread.getDefaultUncaughtExceptionHandler()
        var passed: Throwable? = null
        try {
            Thread.setDefaultUncaughtExceptionHandler { _, t -> passed = t }
            assertNull(lastCrash(dir))
            keepCrashes(dir)
            Thread.getDefaultUncaughtExceptionHandler()!!.uncaughtException(Thread.currentThread(), e)
            assertEquals(e, passed)
            assertTrue(crashTrace(e) in lastCrash(dir)!!)
            forgetCrash(dir)
            assertNull(lastCrash(dir))
        } finally {
            Thread.setDefaultUncaughtExceptionHandler(before)
            dir.deleteRecursively()
        }
    }
}
