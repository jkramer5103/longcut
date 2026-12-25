package io.github.norobb.longcut

import io.github.norobb.longcut.core.Meta
import io.github.norobb.longcut.data.LoadError
import io.github.norobb.longcut.data.RegionException
import io.github.norobb.longcut.data.RegionInfo
import io.github.norobb.longcut.data.download
import io.github.norobb.longcut.data.importRegion
import io.github.norobb.longcut.data.parseInfo
import io.github.norobb.longcut.data.recoverRegions
import io.github.norobb.longcut.data.removeRegion
import io.github.norobb.longcut.ui.regions.regionRows
import com.sun.net.httpserver.HttpServer
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.InetSocketAddress
import java.security.MessageDigest
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class RegionsTest {
    @get:Rule val tmp = TemporaryFolder()

    private val graph = ByteArray(300_000) { it.toByte() }
    private val served = mutableMapOf<String, ByteArray>()
    private val ranges = mutableListOf<String?>()
    /** So viele Bytes der Graph-Datei liefert der Server, bevor er abbricht. */
    private var cut = Int.MAX_VALUE
    private lateinit var server: HttpServer
    private val url get() = "http://127.0.0.1:${server.address.port}"
    private val root by lazy { tmp.newFolder("regions") }

    private fun sha(b: ByteArray) = MessageDigest.getInstance("SHA-256").digest(b).joinToString("") { "%02x".format(it) }
    private fun info(vararg files: Pair<String, ByteArray>, id: String = "denia", date: String = "2026-12-01") =
        """{"id":"$id","name":"Test","osm_date":"$date","files":[${files.joinToString { (n, b) -> """{"name":"$n","size":${b.size},"sha256":"${sha(b)}"}""" }}]}""".encodeToByteArray()

    private fun errorOf(f: () -> Unit) = try { f(); null } catch (e: RegionException) { e.error }

    @Before fun start() {
        served["region.json"] = info("graph.bin" to graph)
        served["graph.bin"] = graph
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/v1/regions/denia/") { x ->
            val name = x.requestURI.path.substringAfterLast('/')
            val body = served[name]
            if (body == null) x.sendResponseHeaders(404, -1) else {
                val range = x.requestHeaders.getFirst("Range")
                if (name == "graph.bin") ranges += range
                val from = range?.removePrefix("bytes=")?.removeSuffix("-")?.toInt() ?: 0
                if (range != null) x.responseHeaders.add("Content-Range", "bytes $from-${body.size - 1}/${body.size}")
                x.sendResponseHeaders(if (range != null) 206 else 200, (body.size - from).toLong())
                val n = if (name == "graph.bin") minOf(cut, body.size - from) else body.size - from
                runCatching { x.responseBody.write(body, from, n); x.responseBody.close() }
            }
            x.close()
        }
        server.start()
    }

    @After fun stop() = server.stop(0)

    @Test fun resumesAfterABreak() {
        cut = 100_000
        assertEquals(LoadError.NET, errorOf { download(url, "denia", root) })
        assertFalse(File(root, "denia").exists())
        // Halbe Downloads dürfen nie wie eine Region aussehen.
        assertFalse(File(root, ".denia.part/graph.bin").exists())
        val partial = recoverRegions(root).getValue("denia")
        assertEquals(100_000L, partial.done)
        cut = Int.MAX_VALUE
        download(url, "denia", root)
        assertEquals("bytes=100000-", ranges.last())
        assertArrayEquals(graph, File(root, "denia/graph.bin").readBytes())
        assertFalse(File(root, ".denia.part").exists())
    }

    @Test fun damagedUpdateKeepsOldRegion() {
        download(url, "denia", root)
        val newer = ByteArray(1000) { 7 }
        served["region.json"] = info("graph.bin" to newer, date = "2026-12-24")
        served["graph.bin"] = ByteArray(1000) { 8 }
        assertEquals(LoadError.CORRUPT, errorOf { download(url, "denia", root) })
        assertArrayEquals(graph, File(root, "denia/graph.bin").readBytes())
        served["graph.bin"] = newer
        download(url, "denia", root)
        assertArrayEquals(newer, File(root, "denia/graph.bin").readBytes())
        removeRegion(root, "denia")
        assertEquals(emptyList<String>(), root.list()!!.toList())
    }

    @Test fun refusesWhenFull() {
        assertEquals(LoadError.SPACE, errorOf { download(url, "denia", root, free = { 1000 }) })
        assertTrue(ranges.isEmpty())
    }

    @Test fun rejectsBadNames() {
        for (bad in listOf("""{"id":"../x"}""", """{"id":"Denia"}""", """{"id":"a","files":[{"name":"../graph.bin","size":1}]}""", """{"id":"a","files":[{"name":"run.sh","size":1}]}""", "nix"))
            assertEquals(bad, LoadError.CORRUPT, errorOf { parseInfo(bad.encodeToByteArray()) })
        assertEquals("a", parseInfo("""{"id":"a","files":[{"name":"map-2026-12-24.pmtiles","size":1}]}""".encodeToByteArray()).id)
    }

    private fun zip(vararg files: Pair<String, ByteArray>) = ByteArrayOutputStream().also { out ->
        ZipOutputStream(out).use { z -> files.forEach { (n, b) -> z.putNextEntry(ZipEntry(n)); z.write(b) } }
    }.toByteArray().inputStream()

    @Test fun importsOnlyCleanArchives() {
        val json = info("graph.bin" to graph, id = "hamburg")
        assertEquals("hamburg", importRegion(zip("region.json" to json, "graph.bin" to graph, "NOTICE" to byteArrayOf(1)), root))
        assertArrayEquals(graph, File(root, "hamburg/graph.bin").readBytes())
        for (bad in listOf(
            zip("region.json" to json, "graph.bin" to graph, "../evil" to byteArrayOf(1)),
            zip("region.json" to json, "graph.bin" to ByteArray(graph.size)),
            zip("region.json" to json),
            zip("graph.bin" to graph),
            "kein zip".encodeToByteArray().inputStream(),
        )) assertEquals(LoadError.CORRUPT, errorOf { importRegion(bad, root) })
        assertEquals(listOf("hamburg"), root.list()!!.toList())
        assertFalse(File(root.parentFile, "evil").exists())
    }

    @Test fun rowsMarkNewerData() {
        val have = listOf(Meta("denia", "Dénia", bbox = listOf(0.0, 0.0, 0.0, 0.0), osmDate = "2026-12-01"))
        val rows = regionRows(have, { 5 }, listOf(RegionInfo("denia", "Dénia", "2026-12-24"), RegionInfo("hamburg", "Hamburg")), emptyMap())
        assertEquals(listOf("denia", "hamburg"), rows.map { it.id })
        assertTrue(rows[0].installed && rows[0].newer)
        assertFalse(rows[1].installed)
        assertNull(rows[1].load)
    }
}
