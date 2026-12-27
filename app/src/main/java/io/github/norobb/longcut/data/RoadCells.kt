package io.github.norobb.longcut.data

import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Err
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.map.meters
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.CRC32
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.sqrt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit

/** A 1/32-degree section in BRouter's indexed RD5 files. */
internal data class RoadCell(val x: Int, val y: Int) {
    val file: String get() {
        val lon = x / 160 * 5 - 180
        val lat = y / 160 * 5 - 90
        return "${if (lon < 0) "W" else "E"}${abs(lon)}_${if (lat < 0) "S" else "N"}${abs(lat)}.rd5"
    }
    val degree get() = x / 32 % 5 * 5 + y / 32 % 5
    val index get() = y % 32 * 32 + x % 32

    companion object {
        fun containing(at: LatLon): RoadCell {
            if (at.size != 2 || at[0] !in -85.0..85.0 || at[1] !in -180.0..180.0) throw CoreError(Err.BAD_REQUEST)
            return RoadCell(((at[1] + 180) * 32).toInt().coerceAtMost(11519), ((at[0] + 90) * 32).toInt())
        }

        /** Sample each leg, keeping only cells within the detour margin. */
        fun corridor(points: List<LatLon>, radius: Double? = null, wide: Boolean = false): List<RoadCell> {
            if (points.size !in 1..12 || radius?.isFinite() == false) throw CoreError(Err.BAD_REQUEST)
            points.forEach { containing(it) }
            val cells = mutableSetOf<RoadCell>()
            var a = points.first()
            for (b in points.drop(1).ifEmpty { points }) {
                val height = 111195.0 / 32
                val width = height * cos(Math.toRadians((a[0] + b[0]) / 2))
                val padding = if (radius != null) {
                    minOf(sqrt(18 * width * height), maxOf(900.0, radius) * if (wide) 1.5 else 1.0)
                } else (meters(a, b) * 0.19).coerceIn(550.0, 1400.0) * if (wide) 3 else 1
                val dx = (b[1] - a[1]) * 32
                val dy = (b[0] - a[0]) * 32
                val steps = maxOf(1, ceil(maxOf(abs(dx), abs(dy)) * 4).toInt())
                if (steps > 480) throw CoreError(Err.TOO_FAR)
                for (i in 0..steps) {
                    val cx = (a[1] + 180) * 32 + dx * i / steps
                    val cy = (a[0] + 90) * 32 + dy * i / steps
                    for (x in maxOf(0, (cx - padding / width).toInt())..minOf(11519, (cx + padding / width).toInt())) {
                        for (y in (cy - padding / height).toInt()..(cy + padding / height).toInt()) {
                            val mx = maxOf(0.0, abs(x + 0.5 - cx) - 0.5) * width
                            val my = maxOf(0.0, abs(y + 0.5 - cy) - 0.5) * height
                            if (mx * mx + my * my <= padding * padding) cells += RoadCell(x, y)
                            if (cells.size > 96) throw CoreError(Err.TOO_FAR)
                        }
                    }
                }
                a = b
            }
            return cells.sortedWith(compareBy({ it.y }, { it.x }))
        }
    }
}

internal data class RoadRange(val file: String, val start: Long, val size: Int, val version: String?) {
    val span get() = "$start-${start + size - 1}"
}

internal data class RoadReply(val data: ByteArray, val version: String, val range: String, val status: Int)

private fun fetchRange(key: RoadRange): RoadReply {
    val c = connect("https://brouter.de/brouter/segments4/" + key.file)
    try {
        c.instanceFollowRedirects = false
        c.readTimeout = 8_000
        c.setRequestProperty("User-Agent", AGENT)
        c.setRequestProperty("Range", "bytes=${key.span}")
        key.version?.let { c.setRequestProperty("If-Match", it) }
        val status = c.responseCode
        val bytes = if (status == 206) c.inputStream.use { it.readAtMost(key.size) } else byteArrayOf()
        return RoadReply(bytes, c.getHeaderField("ETag").orEmpty(), c.getHeaderField("Content-Range").orEmpty(), status)
    } finally {
        c.disconnect()
    }
}

private fun verify(valid: Boolean) { if (!valid) throw IOException("Invalid RD5 range") }

/** A bounded, memory-only cache. The start preview and the route can await the same request. */
internal class RoadStore(private val fetch: (RoadRange) -> RoadReply = ::fetchRange) {
    private val io = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val slots = Semaphore(6)
    private data class Entry(val task: Deferred<RoadReply>, val created: Long)
    private val cache = linkedMapOf<RoadRange, Entry>()
    private var bytes = 0

    @Synchronized private fun remove(key: RoadRange) {
        if (cache.remove(key) != null) bytes -= key.size
    }

    @Synchronized private fun request(key: RoadRange): Deferred<RoadReply> {
        val now = System.nanoTime()
        cache[key]?.let { if (now - it.created < 3_600_000_000_000L) return it.task }
        remove(key)
        while (cache.size >= 192 || bytes + key.size > 24_000_000) remove(cache.keys.first())
        val task = io.async {
            slots.withPermit {
                val reply = fetch(key)
                if (key.start == 0L && reply.status == 404) return@withPermit reply // Open water.
                verify(reply.status == 206 && reply.data.size == key.size && reply.range.startsWith("bytes ${key.span}/"))
                verify(reply.version.isNotBlank() && (key.version == null || reply.version == key.version))
                reply
            }
        }
        cache[key] = Entry(task, now)
        bytes += key.size
        task.invokeOnCompletion { error ->
            if (error != null) synchronized(this) {
                // A daily update invalidates the offset tables. Start the retry with a new header.
                if (cache[key]?.task === task) {
                    remove(key)
                    remove(RoadRange(key.file, 0, 200, null))
                }
            }
        }
        return task
    }

    suspend fun cell(id: RoadCell): ByteArray {
        currentCoroutineContext().ensureActive()
        val header = request(RoadRange(id.file, 0, 200, null)).await()
        if (header.status == 404) return byteArrayOf()
        val head = ByteBuffer.wrap(header.data)
        verify(head.getShort(0).toInt() == 11)
        fun degreeEnd(i: Int) = if (i < 0) 200L else head.getLong(8 * i) and 0xffffffffffffL
        val base = degreeEnd(id.degree - 1)
        val end = degreeEnd(id.degree)
        if (base == end) return byteArrayOf()
        verify(base >= 200 && end >= base + 4096)
        val block = ByteBuffer.wrap(request(RoadRange(id.file, base, 4096, header.version)).await().data)
        fun cellEnd(i: Int) = if (i < 0) 4096L else block.getInt(i * 4).toLong() and 0xffffffffL
        val offset = cellEnd(id.index - 1)
        val limit = cellEnd(id.index)
        verify(cellEnd(1023) == end - base && offset >= 4096 && limit in offset..(end - base))
        if (offset == limit) return byteArrayOf()
        verify(limit - offset in 5..2_097_152)
        val key = RoadRange(id.file, base + offset, (limit - offset).toInt(), header.version)
        val data = request(key).await().data
        val size = data.size - 4
        val crc = CRC32().apply { update(data, 0, size) }.value.toInt().inv() xor 2
        if (crc != ByteBuffer.wrap(data).getInt(size)) {
            remove(key)
            throw IOException("Invalid RD5 checksum")
        }
        return data.copyOf(size)
    }

    suspend fun packet(ids: List<RoadCell>, profile: Profile, country: String): ByteArray = coroutineScope {
        val mode = when (profile) { Profile.FOOT -> 0; Profile.BIKE -> 1; Profile.CAR -> 2; Profile.SCOOTER -> 3 }
        val iso = country.uppercase().takeIf { it.length == 2 && it.all { c -> c in 'A'..'Z' } } ?: "--"
        val workers = Semaphore(6)
        var total = 4
        val parts = ids.map { id ->
            async {
                workers.withPermit {
                    val data = cell(id)
                    synchronized(workers) {
                        total += 12 + data.size
                        if (total > 24_000_000) throw CoreError(Err.TOO_FAR)
                    }
                    data
                }
            }
        }.awaitAll()
        val packet = ByteBuffer.allocate(total).order(ByteOrder.LITTLE_ENDIAN)
        packet.put(0).put(iso.encodeToByteArray()).put(mode.toByte())
        ids.zip(parts).forEach { (id, data) -> packet.putInt(id.x).putInt(id.y).putInt(data.size).put(data) }
        packet.array()
    }
}
