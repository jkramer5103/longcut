package io.github.norobb.longcut.data

import android.content.Context
import android.util.AtomicFile
import io.github.norobb.longcut.core.AppJson
import io.github.norobb.longcut.core.Feat
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.NavState
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Route
import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable

/** Vorlieben aus dem ersten Start. Jede wirkt auf ein oder zwei Merkmale. */
@Serializable
enum class Like(val feats: List<Int>) {
    SEA(listOf(Feat.SEA, Feat.WATER)),
    GREEN(listOf(Feat.GREEN, Feat.FOREST)),
    HISTORIC(listOf(Feat.HISTORIC)),
    VIEW(listOf(Feat.VIEW)),
    QUIET(listOf(Feat.QUIET)),
    SHADE(listOf(Feat.TREE_SHADE, Feat.CANYON)),
}

@Serializable
data class Settings(
    val welcomed: Boolean = false,
    val profile: Profile = Profile.FOOT,
    val likes: Set<Like> = emptySet(),
    /** Aus Rückmeldungen gelernt, je Merkmal −1..1. */
    val learned: List<Float> = List(Feat.COUNT) { 0f },
    val voice: Boolean = true,
) {
    val taste: List<Float>
        get() = List(Feat.COUNT) { f -> (learned[f] + if (likes.any { f in it.feats }) 0.6f else 0f).coerceIn(-1f, 1f) }
}

/** Ein Weg im Rückblick. */
@Serializable
data class Walk(
    /** Startzeit in Unix-Millisekunden, zugleich Schlüssel. */
    val id: Long,
    val end: Long,
    val profile: Profile,
    /** Leer beim Rundweg. */
    val to: String,
    val route: Route,
    val walkedM: Double,
    val arrived: Boolean,
    val liked: Boolean? = null,
)

/** Laufende Führung, damit sie ein Prozess-Ende übersteht. */
@Serializable
data class Session(val route: Route, val profile: Profile, val to: Hit?, val state: NavState?, val started: Long)

/** Kleine JSON-Dateien im privaten Speicher; Schreiben ersetzt die Datei in einem Schritt. */
class Store(ctx: Context) {
    private val dir = ctx.filesDir
    private val walks = File(dir, "walks").apply { mkdirs() }

    fun settings() = read(File(dir, "settings.json"), Settings.serializer()) ?: Settings()
    fun save(s: Settings) = write(File(dir, "settings.json"), Settings.serializer(), s)

    fun recents() = read(File(dir, "recents.json"), HITS) ?: emptyList()
    fun remember(h: Hit): List<Hit> =
        (listOf(h.copy(distM = null)) + recents().filter { it.at != h.at }).take(12).also { write(File(dir, "recents.json"), HITS, it) }
    fun clearRecents() { File(dir, "recents.json").delete() }

    fun session() = read(File(dir, "session.json"), Session.serializer())
    fun save(s: Session?) { File(dir, "session.json").let { if (s == null) it.delete() else write(it, Session.serializer(), s) } }

    fun walks(): List<Walk> =
        walks.listFiles().orEmpty().filter { it.extension == "json" }.mapNotNull { read(it, Walk.serializer()) }.sortedByDescending { it.id }
    fun save(w: Walk) = write(File(walks, "${w.id}.json"), Walk.serializer(), w)
    fun delete(w: Walk) { File(walks, "${w.id}.json").delete() }

    @Synchronized
    private fun <T> read(f: File, s: KSerializer<T>): T? =
        runCatching { AppJson.decodeFromString(s, AtomicFile(f).readFully().decodeToString()) }.getOrNull()

    @Synchronized
    private fun <T> write(f: File, s: KSerializer<T>, v: T) {
        val a = AtomicFile(f)
        val out = a.startWrite()
        try {
            out.write(AppJson.encodeToString(s, v).encodeToByteArray())
            a.finishWrite(out)
        } catch (e: java.io.IOException) {
            a.failWrite(out)
        }
    }

    private companion object { val HITS = kotlinx.serialization.builtins.ListSerializer(Hit.serializer()) }
}
