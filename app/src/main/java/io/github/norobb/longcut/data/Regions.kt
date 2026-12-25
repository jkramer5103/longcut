package io.github.norobb.longcut.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import io.github.norobb.longcut.core.AppJson
import io.github.norobb.longcut.core.Core
import io.github.norobb.longcut.core.Meta
import io.github.norobb.longcut.map.MapFiles
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.zip.ZipInputStream
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer

/** Liegt unter `filesDir/regions/<id>/`. */
fun regionRoot(ctx: Context) = File(ctx.filesDir, "regions").apply { mkdirs() }

/** Kartendateien tragen ihr Datum im Namen, weil MapLibre eine ausgetauschte Datei am selben Pfad nicht neu liest. */
fun mapFiles(ctx: Context, metas: List<Meta>): List<MapFiles> = metas.mapNotNull { m ->
    val files = File(regionRoot(ctx), m.id).listFiles().orEmpty().sortedByDescending { it.name }
    fun find(prefix: String) = files.firstOrNull { it.name.startsWith(prefix) && it.extension == "pmtiles" }?.path
    find("map-")?.let { MapFiles(m.id, it, find("relief-")) }
}

@Serializable
data class RegionFile(val name: String, val size: Long, val sha256: String = "")

/** `region.json` eines Pakets. */
@Serializable
data class RegionInfo(
    val id: String,
    val name: String = "",
    @SerialName("osm_date") val osmDate: String = "",
    val files: List<RegionFile> = emptyList(),
) {
    val size get() = files.sumOf { it.size }
}

enum class LoadError { NET, SPACE, CORRUPT }

class RegionException(val error: LoadError) : Exception(error.name)

private val ID = Regex("[a-z0-9_-]{1,64}")
/** Erlaubnisliste: nur diese Namen landen auf der Platte, Pfade sind damit ausgeschlossen. */
private val NAME = Regex("""graph\.bin|search\.bin|NOTICE|(map|relief)-[0-9-]{1,20}\.pmtiles""")
private val SHA = Regex("[0-9a-f]{64}")
private const val MAX_REGION = 4L shl 30
private const val MAX_INFO = 64 * 1024
/** Bleibt auf dem Gerät immer frei. */
private const val SPARE = 64L shl 20
private const val INFO = "region.json"
private val installing = Any()

fun validId(id: String) = ID.matches(id)

private fun corrupt(): Nothing = throw RegionException(LoadError.CORRUPT)

fun parseInfo(bytes: ByteArray): RegionInfo {
    val i = runCatching { AppJson.decodeFromString(RegionInfo.serializer(), bytes.decodeToString()) }.getOrElse { corrupt() }
    val ok = validId(i.id) && i.files.map { it.name }.toSet().size == i.files.size &&
        i.files.all { NAME.matches(it.name) && it.size in 0..MAX_REGION && (it.sha256.isEmpty() || SHA.matches(it.sha256)) } &&
        i.size <= MAX_REGION
    return if (ok) i else corrupt()
}

/** Unfertiges heißt nie `graph.bin`, sonst lädt der Kern den halben Ordner als Region. */
private fun partName(n: String) = if (n == "graph.bin") "graph.bin.tmp" else n

internal fun sha256(f: File): String {
    val d = MessageDigest.getInstance("SHA-256")
    f.inputStream().use { s ->
        val b = ByteArray(1 shl 16)
        while (true) d.update(b, 0, s.read(b).takeIf { it >= 0 } ?: break)
    }
    return d.digest().joinToString("") { "%02x".format(it) }
}

private fun connect(url: String) = (URL(url).openConnection() as HttpURLConnection).apply {
    connectTimeout = 8_000
    readTimeout = 30_000
    // Sonst packt Android um, und Bereichsangaben passen nicht mehr zur Datei.
    setRequestProperty("Accept-Encoding", "identity")
}

private fun InputStream.readAtMost(max: Int): ByteArray {
    val out = ByteArrayOutputStream()
    val b = ByteArray(8192)
    while (true) {
        val n = read(b)
        if (n < 0) return out.toByteArray()
        if (out.size() + n > max) corrupt()
        out.write(b, 0, n)
    }
}

private fun infoBytes(server: String, id: String): ByteArray {
    val c = connect("$server/v1/regions/$id/$INFO")
    if (c.responseCode != 200) throw IOException("HTTP ${c.responseCode}")
    return c.inputStream.use { it.readAtMost(MAX_INFO) }
}

/** Angebot des Servers. Die Größen stehen erst in der `region.json` jeder Region. */
fun catalog(server: String): List<RegionInfo> {
    val c = connect("$server/v1/call")
    c.doOutput = true
    c.setRequestProperty("Content-Type", "application/json")
    c.outputStream.use { it.write("""{"m":"regions","p":{}}""".encodeToByteArray()) }
    val metas = Core.decode(c.inputStream.use { it.readAtMost(MAX_INFO) }, ListSerializer(Meta.serializer()))
    val infos = metas.filter { validId(it.id) }.mapNotNull { m ->
        runCatching { parseInfo(infoBytes(server, m.id)) }.getOrNull()?.takeIf { it.id == m.id }
    }
    if (infos.isEmpty() && metas.isNotEmpty()) throw IOException("region.json")
    return infos
}

/** Holt den Rest einer Datei; was schon da ist, bleibt bei Abbruch erhalten. */
internal fun fetch(url: String, f: File, size: Long, check: () -> Unit, at: (Long) -> Unit) {
    if (f.length() > size) f.delete()
    var have = f.length()
    if (f.exists() && have == size) return
    val c = connect(url)
    if (have > 0) c.setRequestProperty("Range", "bytes=$have-")
    val append = when (c.responseCode) {
        206 -> c.getHeaderField("Content-Range")?.startsWith("bytes $have-") == true || run { f.delete(); corrupt() }
        200 -> false
        416 -> { f.delete(); corrupt() }
        else -> throw IOException("HTTP ${c.responseCode}")
    }
    if (!append) have = 0
    c.inputStream.use { input ->
        FileOutputStream(f, append).use { out ->
            val b = ByteArray(1 shl 16)
            while (true) {
                check()
                val n = input.read(b)
                if (n < 0) break
                if (have + n > size) { f.delete(); corrupt() }
                out.write(b, 0, n)
                have += n
                at(have)
            }
        }
    }
    if (have < size) throw IOException("kurz")
}

/** Ersetzt die Region erst, wenn die neue vollständig geprüft ist. */
private fun install(root: File, id: String, part: File) = synchronized(installing) {
    val tmp = File(part, partName("graph.bin"))
    val target = File(root, id)
    val old = File(root, ".$id.old")
    old.deleteRecursively()
    if (!tmp.renameTo(File(part, "graph.bin"))) throw IOException("rename")
    if (target.exists() && !target.renameTo(old)) throw IOException("rename")
    if (!part.renameTo(target)) {
        old.renameTo(target)
        throw IOException("rename")
    }
    old.deleteRecursively()
}

fun removeRegion(root: File, id: String) = synchronized(installing) {
    if (!validId(id)) return@synchronized
    val old = File(root, ".$id.old")
    old.deleteRecursively()
    if (File(root, id).renameTo(old)) old.deleteRecursively()
}

/** Lädt nach `.<id>.part/`, setzt dort fort, prüft und installiert. */
fun download(
    server: String,
    id: String,
    root: File,
    free: () -> Long = { root.usableSpace },
    check: () -> Unit = {},
    progress: (done: Long, total: Long) -> Unit = { _, _ -> },
) {
    require(validId(id))
    try {
        val raw = infoBytes(server, id)
        val info = parseInfo(raw)
        if (info.id != id || info.files.any { it.sha256.isEmpty() } || info.files.none { it.name == "graph.bin" }) corrupt()
        val part = File(root, ".$id.part")
        // Neuer Stand auf dem Server: Reste des alten passen nicht dazu.
        if (File(part, INFO).let { it.exists() && !it.readBytes().contentEquals(raw) }) part.deleteRecursively()
        part.mkdirs()
        File(part, INFO).writeBytes(raw)
        fun file(f: RegionFile) = File(part, partName(f.name))
        val missing = info.files.sumOf { it.size - file(it).length().coerceAtMost(it.size) }
        if (free() < missing + SPARE) throw RegionException(LoadError.SPACE)
        var done = 0L
        for (f in info.files) {
            fetch("$server/v1/regions/$id/${f.name}", file(f), f.size, check) { progress(done + it, info.size) }
            done += f.size
            progress(done, info.size)
        }
        for (f in info.files) {
            check()
            if (sha256(file(f)) != f.sha256) { file(f).delete(); corrupt() }
        }
        install(root, id, part)
    } catch (e: IOException) {
        throw RegionException(if (free() < SPARE) LoadError.SPACE else LoadError.NET)
    }
}

/** Liest eine `.longcut`-Datei (ZIP mit den Dateien einer Region) und gibt die Region-ID zurück. */
fun importRegion(input: InputStream, root: File, free: () -> Long = { root.usableSpace }, check: () -> Unit = {}): String {
    val dir = File(root, ".import~")
    dir.deleteRecursively()
    dir.mkdirs()
    try {
        var total = 0L
        ZipInputStream(input).use { zip ->
            val b = ByteArray(1 shl 16)
            while (true) {
                val e = zip.nextEntry ?: break
                if (e.isDirectory || (e.name != INFO && !NAME.matches(e.name))) corrupt()
                val f = File(dir, partName(e.name))
                if (f.exists()) corrupt()
                f.outputStream().use { out ->
                    var size = 0L
                    while (true) {
                        check()
                        val n = zip.read(b)
                        if (n < 0) break
                        size += n
                        total += n
                        if (total > MAX_REGION || (e.name == INFO && size > MAX_INFO)) corrupt()
                        if (free() < SPARE) throw RegionException(LoadError.SPACE)
                        out.write(b, 0, n)
                    }
                }
            }
        }
        val json = File(dir, INFO)
        if (!json.exists() || !File(dir, partName("graph.bin")).exists()) corrupt()
        val info = parseInfo(json.readBytes())
        for (f in info.files) {
            val file = File(dir, partName(f.name))
            if (!file.exists() || file.length() != f.size || (f.sha256.isNotEmpty() && sha256(file) != f.sha256)) corrupt()
        }
        install(root, info.id, dir)
        return info.id
    } catch (e: IOException) {
        throw RegionException(if (free() < SPARE) LoadError.SPACE else LoadError.CORRUPT)
    } finally {
        dir.deleteRecursively()
    }
}

/** Räumt nach einem Prozess-Ende auf und meldet angefangene Downloads. */
fun recoverRegions(root: File): Map<String, Load> {
    val partial = mutableMapOf<String, Load>()
    for (d in root.listFiles().orEmpty()) {
        val name = d.name
        if (name == ".import~") d.deleteRecursively()
        else if (name.startsWith(".") && name.endsWith(".old")) {
            val target = File(root, name.drop(1).removeSuffix(".old"))
            if (target.exists() || !d.renameTo(target)) d.deleteRecursively()
        } else if (name.startsWith(".") && name.endsWith(".part")) {
            File(d, "graph.bin").renameTo(File(d, partName("graph.bin")))
            val i = runCatching { parseInfo(File(d, INFO).readBytes()) }.getOrNull() ?: continue
            val done = i.files.sumOf { File(d, partName(it.name)).length().coerceAtMost(it.size) }
            partial[i.id] = Load(i.name, done, i.size, running = false)
        }
    }
    return partial
}

data class Load(val name: String, val done: Long, val total: Long, val running: Boolean, val error: LoadError? = null)

enum class Catalog { NO_SERVER, LOADING, FAILED, OK }

/** Lebt am Prozess, damit ein Download das Verlassen der Seite übersteht. Aufrufe nur vom Main-Thread. */
class RegionLoader(private val root: File, private val server: String, private val reload: suspend () -> Unit) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val jobs = HashMap<String, Job>()

    val loads = mutableStateMapOf<String, Load>().apply { putAll(recoverRegions(root)) }
    var catalog by mutableStateOf(if (server.isEmpty()) Catalog.NO_SERVER else Catalog.LOADING)
        private set
    var offers by mutableStateOf(emptyList<RegionInfo>())
        private set
    var importing by mutableStateOf(false)
        private set
    var importError by mutableStateOf<LoadError?>(null)
        private set
    /** Die Oberfläche liest dann die Regionen neu. */
    var onChange: () -> Unit = {}

    fun sizeOf(id: String) = File(root, id).listFiles().orEmpty().sumOf { it.length() }

    private suspend fun changed() {
        runCatching { reload() }
        onChange()
    }

    fun refresh() {
        if (server.isEmpty()) return
        catalog = Catalog.LOADING
        scope.launch {
            val r = runCatching { catalog(server) }
            r.onSuccess { offers = it }
            catalog = if (r.isSuccess) Catalog.OK else Catalog.FAILED
        }
    }

    fun start(id: String) {
        if (server.isEmpty() || !validId(id) || loads[id]?.running == true) return
        val offer = offers.firstOrNull { it.id == id }
        val before = loads[id]
        loads[id] = Load(offer?.name ?: before?.name ?: id, before?.done ?: 0, before?.total ?: offer?.size ?: 0, running = true)
        val previous = jobs[id]
        jobs[id] = scope.launch {
            // Der alte Lauf darf nicht mehr in dieselbe Datei schreiben.
            previous?.join()
            try {
                download(server, id, root, check = { ensureActive() }) { done, total ->
                    // Gesperrt, damit ein gleichzeitiges „Pausieren“ nicht überschrieben wird.
                    synchronized(loads) {
                        val l = loads[id]
                        if (isActive && l != null && (done == total || done - l.done > total / 500 || total != l.total)) loads[id] = l.copy(done = done, total = total)
                    }
                }
                loads.remove(id)
                changed()
            } catch (e: RegionException) {
                synchronized(loads) { if (isActive) loads[id]?.let { loads[id] = it.copy(running = false, error = e.error) } }
            }
        }
    }

    fun pause(id: String) = synchronized(loads) {
        jobs[id]?.cancel()
        loads[id]?.let { loads[id] = it.copy(running = false) }
    }

    fun discard(id: String) {
        val previous = jobs[id]
        synchronized(loads) {
            previous?.cancel()
            loads.remove(id)
        }
        jobs[id] = scope.launch {
            previous?.cancelAndJoin()
            File(root, ".$id.part").deleteRecursively()
        }
    }

    fun delete(id: String) {
        scope.launch {
            removeRegion(root, id)
            changed()
        }
    }

    fun import(open: () -> InputStream?) {
        if (importing) return
        importing = true
        importError = null
        scope.launch {
            try {
                val input = runCatching { open() }.getOrNull() ?: throw RegionException(LoadError.CORRUPT)
                importRegion(input, root)
                changed()
            } catch (e: Exception) {
                // Fremde Datei: auch ein kaputter Dateianbieter darf die App nicht beenden.
                importError = (e as? RegionException)?.error ?: LoadError.CORRUPT
            } finally {
                importing = false
            }
        }
    }
}
