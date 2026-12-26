package io.github.norobb.longcut.data

import io.github.norobb.longcut.BuildConfig
import java.io.IOException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Hier und nur hier steht, woher neue Fassungen der App kommen. */
const val LATEST_URL = "https://api.github.com/repos/norobb/longcut/releases/latest"
/** The one prerelease that always holds the newest build of main. */
const val CI_URL = "https://api.github.com/repos/norobb/longcut/releases/tags/ci"
private const val ASSETS = "https://github.com/norobb/longcut/releases/download/"
private const val MAX_APK = 500L shl 20
private val SHA = Regex("sha256:([0-9a-f]{64})")

/** Which kind of build: [ci] = the newest of main instead of a release, [debug] = the debug APK. */
data class Channel(val ci: Boolean, val debug: Boolean)

/** The build that runs; [run] is its CI run, 0 for any other build. */
data class Installed(val version: String, val run: Int, val debug: Boolean) {
    val channel get() = Channel(run > 0, debug)
}

val INSTALLED = Installed(BuildConfig.VERSION_NAME, BuildConfig.CI_RUN, BuildConfig.DEBUG)
/** The version as it is shown; a CI build already says so in its name. */
val SHOWN_VERSION = BuildConfig.VERSION_NAME + if (BuildConfig.DEBUG) " debug" else ""

/** What the settings ask for; without a choice, the kind that is installed. */
fun Settings.channel(now: Channel = INSTALLED.channel) = Channel(ci ?: now.ci, debugApk ?: now.debug)

/** [sameCode]: may carry the installed versionCode, being a deliberate switch or a newer CI run. */
data class Release(
    val version: String, val notes: String, val url: String, val sha256: String, val size: Long,
    val run: Int = 0, val debug: Boolean = false, val sameCode: Boolean = false,
) {
    val channel get() = Channel(run > 0, debug)
}

private fun numbers(version: String): List<Int>? =
    Regex("""^v?(\d{1,4})\.(\d{1,4})\.(\d{1,4})""").find(version)?.groupValues?.drop(1)?.map(String::toInt)

/** `tag` wie „v1.2.0“ gegen `versionName`; Unlesbares ist nie neuer. */
fun isNewer(tag: String, current: String): Boolean {
    val a = numbers(tag) ?: return false
    val b = numbers(current) ?: return false
    return a.indices.firstOrNull { a[it] != b[it] }?.let { a[it] > b[it] } == true
}

private val JsonElement?.obj get() = this as? JsonObject
private val JsonElement?.str get() = (this as? JsonPrimitive)?.takeIf { it.isString }?.content

/**
 * The build of `want` to offer, from GitHub's answer for that channel; null when there is nothing to offer.
 * A newer one always, and the same version resp. run only when the kind of build changes.
 */
fun parseRelease(bytes: ByteArray, want: Channel, have: Installed): Release? {
    val o = runCatching { Json.parseToJsonElement(bytes.decodeToString()) }.getOrNull().obj ?: return null
    val assets = (o["assets"] as? JsonArray)?.mapNotNull { it.obj }.orEmpty()
    val notes = o["body"].str.orEmpty().lineSequence().joinToString("\n") { clean(it, 200) }.trim().take(2000)
    val switch = want != have.channel
    val suffix = if (want.debug) "-debug" else ""

    fun build(a: JsonObject, version: String, run: Int): Release? {
        // Ohne Prüfsumme des Servers wird nichts geladen.
        val sha = a["digest"].str?.let { SHA.matchEntire(it) }?.groupValues?.get(1) ?: return null
        val url = a["browser_download_url"].str?.takeIf { it.startsWith(ASSETS) && ".." !in it } ?: return null
        val size = (a["size"] as? JsonPrimitive)?.content?.toLongOrNull()?.takeIf { it in 1..MAX_APK } ?: return null
        return Release(version, notes, url, sha, size, run, want.debug, want.ci || switch)
    }

    if (want.ci) {
        val name = Regex("""longcut-ci-(\d{1,9})$suffix\.apk""")
        // During an upload old and new files lie side by side: the highest run that is complete.
        return assets.mapNotNull { a ->
            val run = name.matchEntire(a["name"].str.orEmpty())?.groupValues?.get(1)?.toInt() ?: return@mapNotNull null
            if (run > have.run || switch && run == have.run) build(a, "CI $run", run) else null
        }.maxByOrNull { it.run }
    }
    val tag = o["tag_name"].str ?: return null
    val same = numbers(tag).let { it != null && it == numbers(have.version) }
    if (!isNewer(tag, have.version) && !(switch && same)) return null
    val version = tag.removePrefix("v")
    return assets.firstOrNull { it["name"].str == "longcut-$version$suffix.apk" }?.let { build(it, version, 0) }
}

/** From CI back to normal while the last release is older: Android does not go back, so it takes the next one. */
fun waitsForRelease(found: Release?, want: Channel, have: Installed) = found == null && !want.ci && have.run > 0

/** Android refuses a lower versionCode; an equal one is only taken for a switch or a newer CI run. */
fun installable(new: Long, old: Long, sameCode: Boolean) = new > old || sameCode && new == old

/** Wirft bei Netzfehlern; „noch keine Ausgabe“ (404) ist einfach nichts. */
@Throws(IOException::class)
fun latest(url: String): ByteArray? = get(url, 1024 * 1024) { it.setRequestProperty("Accept", "application/vnd.github+json") }
