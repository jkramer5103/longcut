package io.github.norobb.longcut.data

import io.github.norobb.longcut.core.LatLon
import java.net.URLEncoder
import java.text.Normalizer
import java.util.Locale
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Fotos von Wikimedia Commons und offene Bewertungen von Mangrove zu einem Ort. */
data class Photo(val thumb: String, val page: String, val author: String, val license: String)

/** `rating` 0 bis 100 wie bei Mangrove. */
data class Review(val rating: Int?, val text: String)

private fun enc(s: String) = URLEncoder.encode(s, "UTF-8")

fun commonsUrl(at: LatLon) = "https://commons.wikimedia.org/w/api.php?action=query&format=json&formatversion=2&generator=geosearch" +
    "&ggscoord=${at[0]}%7C${at[1]}&ggsradius=400&ggslimit=12&ggsnamespace=6&prop=imageinfo&iiprop=url%7Cextmetadata%7Cmime" +
    "&iiextmetadatafilter=Artist%7CLicenseShortName&iiurlwidth=640"

private fun json(bytes: ByteArray) = runCatching { Json.parseToJsonElement(bytes.decodeToString()) }.getOrNull() as? JsonObject
private val JsonElement?.obj get() = this as? JsonObject
private val JsonElement?.list get() = (this as? JsonArray).orEmpty()
private val JsonElement?.str get() = (this as? JsonPrimitive)?.takeIf { it.isString }?.content

/** Nur https auf Servern der Wikimedia: die Adressen kommen aus der Antwort. */
private fun wikimedia(url: String?) = url?.takeIf { u ->
    u.startsWith("https://") && runCatching { java.net.URI(u).host }.getOrNull()?.endsWith(".wikimedia.org") == true
}

private fun plain(html: String?) = clean(html.orEmpty().replace(Regex("<[^>]*>"), "").replace("&amp;", "&").replace("&quot;", "\"").replace("&#039;", "'"), 80)

/** Nur JPEG: Karten, Wappen und Pläne sind keine Fotos. */
fun parseCommons(bytes: ByteArray): List<Photo> = json(bytes)?.get("query").obj?.get("pages").list.mapNotNull { p ->
    val info = p.obj?.get("imageinfo").list.firstOrNull().obj ?: return@mapNotNull null
    if (info["mime"].str != "image/jpeg") return@mapNotNull null
    val meta = info["extmetadata"].obj
    Photo(
        wikimedia(info["thumburl"].str) ?: return@mapNotNull null,
        wikimedia(info["descriptionurl"].str) ?: return@mapNotNull null,
        plain(meta?.get("Artist").obj?.get("value").str).ifEmpty { "Wikimedia Commons" },
        plain(meta?.get("LicenseShortName").obj?.get("value").str),
    )
}

/** Ohne Namen: der Dienst sucht sonst wörtlich danach. Die Zuordnung macht [parseReviews]. */
fun mangroveUrl(at: LatLon) = "https://api.mangrove.reviews/reviews?limit=50&sub=" + enc("geo:${at[0]},${at[1]}?u=100")

private fun bare(s: String) = Normalizer.normalize(s.lowercase(Locale.ROOT), Normalizer.Form.NFD).filter { it.isLetterOrDigit() }

/** Mangrove sucht nur nach Nähe: was einen anderen Namen trägt, gehört zum Nachbarn. */
fun parseReviews(bytes: ByteArray, name: String): List<Review> = json(bytes)?.get("reviews").list.mapNotNull { r ->
    val p = r.obj?.get("payload").obj ?: return@mapNotNull null
    val query = p["sub"].str?.substringAfter('?', "")?.split('&')?.firstOrNull { it.startsWith("q=") }?.drop(2) ?: return@mapNotNull null
    val theirs = bare(runCatching { java.net.URLDecoder.decode(query, "UTF-8") }.getOrDefault(query))
    val ours = bare(name)
    if (theirs.isEmpty() || ours.isEmpty() || !(theirs.contains(ours) || ours.contains(theirs))) return@mapNotNull null
    val rating = (p["rating"] as? JsonPrimitive)?.takeUnless { it.isString }?.content?.toIntOrNull()?.takeIf { it in 0..100 }
    val text = clean(p["opinion"].str, 600)
    if (rating == null && text.isEmpty()) null else Review(rating, text)
}

/** Mittel in Sternen von 0 bis 5; null ohne eine Wertung. */
fun stars(reviews: List<Review>): Double? = reviews.mapNotNull { it.rating }.takeIf { it.isNotEmpty() }?.average()?.div(20)
