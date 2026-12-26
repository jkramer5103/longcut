package io.github.norobb.longcut.data

import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URLEncoder
import java.util.Locale

/** The issue forms in `.github/ISSUE_TEMPLATE`; their field ids are the query parameters. */
enum class ReportKind(val template: String) { BUG("bug.yml"), ROUTE("route.yml"), IDEA("idea.yml") }

private const val NEW_ISSUE = "https://github.com/norobb/longcut/issues/new"
/** GitHub turns longer addresses away. */
const val MAX_URL = 7000

/** What is added to a report: nothing about where one is, only what helps to reproduce it. */
fun reportDetails(version: String, model: String, android: String, language: String, regions: List<String>, route: String?) = listOfNotNull(
    "Longcut $version", model, "Android $android", "Language: $language",
    "Regions: ${regions.joinToString().ifEmpty { "none" }}", route?.let { "Route: $it" },
).joinToString("\n")

private fun encoded(s: String) = URLEncoder.encode(s, "UTF-8").replace("+", "%20")

/** The new-issue page with the form filled in. `idea.yml` only has `what`, only `bug.yml` has `log`. */
fun issueUrl(kind: ReportKind, what: String, details: String, log: String): String {
    var text = what
    var trace = if (kind == ReportKind.BUG) log else ""
    while (true) {
        val url = buildString {
            append("$NEW_ISSUE?template=${kind.template}&what=${encoded(text)}")
            if (kind != ReportKind.IDEA) append("&details=${encoded(details)}")
            if (trace.isNotEmpty()) append("&log=${encoded(trace)}")
        }
        if (url.length <= MAX_URL || text.isEmpty() && trace.isEmpty()) return url
        // A character takes at most 9 in the address: never cuts more than needed. The log goes first.
        val cut = maxOf(1, (url.length - MAX_URL) / 9)
        if (trace.isNotEmpty()) trace = trace.dropLast(cut) else text = text.dropLast(cut)
    }
}

/** The public ntfy topic that `.github/workflows/reports.yml` turns into issues: for people without a GitHub account. */
private const val REPORTS = "https://ntfy.sh/longcut-app-reports"
/** ntfy makes an attachment of anything over 4,096 bytes, and the workflow never reads those. */
const val MAX_REPORT = 3900

/** The report as plain text, at most [MAX_REPORT] bytes: the log is cut first, then the text. */
fun reportBody(kind: ReportKind, what: String, details: String, log: String): String {
    var text = what.trim()
    var trace = if (kind == ReportKind.BUG) log.trim() else ""
    while (true) {
        val body = listOf(text, details.takeIf { kind != ReportKind.IDEA }.orEmpty(), trace).filter { it.isNotBlank() }.joinToString("\n\n")
        val over = body.encodeToByteArray().size - MAX_REPORT
        if (over <= 0 || text.isEmpty() && trace.isEmpty()) return body
        // A char takes at most 3 bytes: never cuts more than needed.
        fun String.shorter() = dropLast(maxOf(1, over / 3)).let { if (it.lastOrNull()?.isHighSurrogate() == true) it.dropLast(1) else it }
        if (trace.isNotEmpty()) trace = trace.shorter() else text = text.shorter()
    }
}

/** Blocking. False if it did not arrive. */
fun postReport(kind: ReportKind, body: String, url: String = REPORTS): Boolean = try {
    val c = URI(url).toURL().openConnection() as HttpURLConnection
    try {
        c.connectTimeout = 10_000
        c.readTimeout = 20_000
        c.instanceFollowRedirects = false
        c.doOutput = true
        c.setRequestProperty("Title", kind.name.lowercase(Locale.ROOT))
        c.setRequestProperty("Content-Type", "text/plain; charset=utf-8")
        c.setRequestProperty("User-Agent", AGENT)
        c.outputStream.use { it.write(body.encodeToByteArray()) }
        c.responseCode == 200
    } finally {
        c.disconnect()
    }
} catch (_: IOException) {
    false
}

/** Class names and frames only: the messages of exceptions can hold coordinates or what was searched for. */
fun crashTrace(e: Throwable): String = buildString {
    generateSequence(e) { it.cause }.take(4).forEachIndexed { i, t ->
        appendLine((if (i > 0) "Caused by: " else "") + t.javaClass.name)
        t.stackTrace.take(16).forEach {
            // In a release R8 puts its mapping id and renumbered lines there: long, and nothing without the mapping.
            val where = if (it.fileName?.startsWith("r8-map-id") == true) "" else "(${it.fileName}:${it.lineNumber})"
            appendLine("  at ${it.className}.${it.methodName}$where")
        }
    }
}

private fun crashFile(dir: File) = File(dir, "crash.txt")

/** Keeps the last crash on the device, then lets Android do what it always does. */
fun keepCrashes(dir: File) {
    val before = Thread.getDefaultUncaughtExceptionHandler()
    Thread.setDefaultUncaughtExceptionHandler { thread, e ->
        runCatching { crashFile(dir).writeText("Longcut $SHOWN_VERSION\n${crashTrace(e)}") }
        before?.uncaughtException(thread, e)
    }
}

fun lastCrash(dir: File) = crashFile(dir).takeIf { it.isFile }?.let { runCatching { it.readText() }.getOrNull() }
fun forgetCrash(dir: File) { crashFile(dir).delete() }
