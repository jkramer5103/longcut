package io.github.norobb.longcut.core

import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import io.github.norobb.longcut.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.nullable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

class CoreError(val err: Err) : Exception(err.name)

val AppJson = Json { ignoreUnknownKeys = true; explicitNulls = false; encodeDefaults = true }

/** Alle Aufrufe an den Kern. Rechnet nie im Main-Thread und wirft [CoreError]. */
class Core(root: File) {
    private val raw: (ByteArray) -> ByteArray? = connect(root)

    suspend fun regions() = call("regions", NONE, ListSerializer(Meta.serializer()))
    suspend fun reload() = call("reload", NONE, ListSerializer(Meta.serializer()))
    suspend fun search(r: SearchReq) = call("search", enc(SearchReq.serializer(), r), ListSerializer(Hit.serializer()))
    suspend fun reverse(at: LatLon) = call("reverse", place(at), Hit.serializer().nullable)
    suspend fun sun(at: LatLon, time: Long) = call("sun", JsonObject(place(at) + ("time" to JsonPrimitive(time))), Sun.serializer())
    suspend fun navStart(route: Route, profile: Profile, state: NavState?) = call(
        "nav_start",
        buildJsonObject {
            put("route", enc(Route.serializer(), route))
            put("profile", enc(Profile.serializer(), profile))
            state?.let { put("state", enc(NavState.serializer(), it)) }
        },
        NavView.serializer().nullable,
    )
    suspend fun navFix(fix: Fix) = call("nav_fix", enc(Fix.serializer(), fix), NavView.serializer())
    suspend fun navStop() { call("nav_stop", NONE, JsonElement.serializer().nullable) }

    /** `server = true` schickt Start, Ziel und Geschmack an den eigenen Server; nur nach Zustimmung aufrufen. */
    suspend fun route(r: RouteReq, server: Boolean = false) = call("route", enc(RouteReq.serializer(), r), Routes.serializer(), server)
    suspend fun round(r: RoundReq) = call("round", enc(RoundReq.serializer(), r), Routes.serializer())

    private suspend fun <T> call(method: String, p: JsonElement, out: KSerializer<T>, server: Boolean = false): T =
        withContext(if (server) Dispatchers.IO else Dispatchers.Default) {
            val req = buildJsonObject { put("m", method); put("p", p) }.toString().encodeToByteArray()
            val bytes = (if (server) post(req) else raw(req)) ?: throw CoreError(Err.INTERNAL)
            decode(bytes, out)
        }

    private fun post(req: ByteArray): ByteArray = try {
        val c = URL(BuildConfig.SERVER + "/v1/call").openConnection() as HttpURLConnection
        c.connectTimeout = 8_000
        c.readTimeout = 30_000
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write(req) }
        c.inputStream.use { it.readBytes() }
    } catch (e: java.io.IOException) {
        throw CoreError(Err.OFFLINE)
    }

    companion object {
        /** Ohne hinterlegte Adresse gibt es keine Serverfunktionen. */
        val hasServer = BuildConfig.SERVER.isNotEmpty()

        private val NONE = JsonObject(emptyMap())
        private fun place(at: LatLon) = buildJsonObject { put("at", enc(ListSerializer(kotlinx.serialization.serializer<Double>()), at)) }
        private fun <T> enc(s: KSerializer<T>, v: T) = AppJson.encodeToJsonElement(s, v)

        fun <T> decode(bytes: ByteArray, out: KSerializer<T>): T {
            val o = AppJson.parseToJsonElement(bytes.decodeToString()) as JsonObject
            o["err"]?.let { e ->
                throw CoreError(runCatching { AppJson.decodeFromJsonElement(Err.serializer(), e) }.getOrDefault(Err.INTERNAL))
            }
            return AppJson.decodeFromJsonElement(out, o.getValue("ok"))
        }

        private fun connect(root: File): (ByteArray) -> ByteArray? {
            val h = Native.open(root.path)
            val native = { req: ByteArray -> Native.call(h, req) }
            // Nur bis echte Regionsdaten vorliegen: Attrappe aus src/debug für Suche und Routen.
            if (BuildConfig.DEBUG && root.walk().maxDepth(2).none { it.name == "graph.bin" }) {
                @Suppress("UNCHECKED_CAST")
                return Class.forName("io.github.norobb.longcut.core.Fake").constructors.first().newInstance(root, native) as (ByteArray) -> ByteArray?
            }
            return native
        }
    }
}
