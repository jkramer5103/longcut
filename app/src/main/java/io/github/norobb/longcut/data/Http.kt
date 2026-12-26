package io.github.norobb.longcut.data

import io.github.norobb.longcut.BuildConfig
import java.io.IOException
import java.net.HttpURLConnection

/** Nennt nur die App: nichts über Gerät oder Nutzer. */
val AGENT = "Longcut/${BuildConfig.VERSION_NAME} (Android)"

/**
 * Eine Antwort aus dem Netz, nur über https, mit Frist und Größendeckel; null bei 404.
 * [on] bekommt die Verbindung, damit ein Abbruch sie trennen kann.
 */
fun get(url: String, max: Int = 512 * 1024, on: (HttpURLConnection) -> Unit = {}): ByteArray? {
    require(url.startsWith("https://"))
    val c = connect(url)
    c.readTimeout = 12_000
    c.setRequestProperty("User-Agent", AGENT)
    on(c)
    try {
        return when (val code = c.responseCode) {
            200 -> c.inputStream.use { it.readAtMost(max) }
            404 -> null
            else -> throw IOException("HTTP $code")
        }
    } catch (e: RegionException) {
        throw IOException("zu groß")
    } finally {
        c.disconnect()
    }
}

/** Fremder Text: ohne Steuerzeichen und gekürzt. */
fun clean(s: String?, max: Int = 120): String =
    s.orEmpty().map { if (it.isISOControl() || it in '\u202A'..'\u202E' || it in '\u2066'..'\u2069') ' ' else it }.joinToString("").trim().take(max)
