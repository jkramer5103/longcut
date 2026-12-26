package io.github.norobb.longcut.data

import java.io.IOException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Hier und nur hier steht, woher neue Fassungen der App kommen. */
const val LATEST_URL = "https://api.github.com/repos/norobb/longcut/releases/latest"
private const val ASSETS = "https://github.com/norobb/longcut/releases/download/"
private const val MAX_APK = 500L shl 20
private val SHA = Regex("sha256:([0-9a-f]{64})")

data class Release(val version: String, val notes: String, val url: String, val sha256: String, val size: Long)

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

/** Die neuere Fassung mit ihrer APK; null, wenn nichts Brauchbares Neueres da ist. */
fun parseRelease(bytes: ByteArray, current: String): Release? {
    val o = runCatching { Json.parseToJsonElement(bytes.decodeToString()) }.getOrNull().obj ?: return null
    val tag = o["tag_name"].str?.takeIf { isNewer(it, current) } ?: return null
    val asset = (o["assets"] as? JsonArray)?.mapNotNull { it.obj }?.firstOrNull { it["name"].str?.endsWith(".apk") == true } ?: return null
    // Ohne Prüfsumme des Servers wird nichts geladen.
    val sha = asset["digest"].str?.let { SHA.matchEntire(it) }?.groupValues?.get(1) ?: return null
    val url = asset["browser_download_url"].str?.takeIf { it.startsWith(ASSETS) && ".." !in it } ?: return null
    val size = (asset["size"] as? JsonPrimitive)?.content?.toLongOrNull()?.takeIf { it in 1..MAX_APK } ?: return null
    val notes = o["body"].str.orEmpty().lineSequence().joinToString("\n") { clean(it, 200) }.trim().take(2000)
    return Release(tag.removePrefix("v"), notes, url, sha, size)
}

/** Wirft bei Netzfehlern; „noch keine Ausgabe“ (404) ist einfach nichts. */
@Throws(IOException::class)
fun latest(): ByteArray? = get(LATEST_URL, 1024 * 1024) { it.setRequestProperty("Accept", "application/vnd.github+json") }
