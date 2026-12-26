package io.github.norobb.longcut.core

import java.io.File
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
    suspend fun places(r: PlacesReq) = call("places", enc(PlacesReq.serializer(), r), ListSerializer(Place.serializer()))
    suspend fun place(r: PlaceReq) = call("place", enc(PlaceReq.serializer(), r), Place.serializer().nullable)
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

    suspend fun route(r: RouteReq) = call("route", enc(RouteReq.serializer(), r), Routes.serializer())
    /** Kennt die Bibliothek das noch nicht, ist es ein [CoreError]. */
    suspend fun cameras(r: CameraReq) = call("cameras", enc(CameraReq.serializer(), r), ListSerializer(Camera.serializer()))
    suspend fun round(r: RoundReq) = call("round", enc(RoundReq.serializer(), r), Routes.serializer())

    /** The code for a link. */
    suspend fun share(r: ShareReq) = withContext(Dispatchers.Default) { call("share", enc(ShareReq.serializer(), r), Code.serializer()).code }
    /** Throws for anything damaged, cut off or from a newer version. */
    suspend fun openShare(code: String) = call("open_share", enc(Code.serializer(), Code(code)), SharedTrip.serializer())

    private suspend fun <T> call(method: String, p: JsonElement, out: KSerializer<T>): T = withContext(Dispatchers.Default) {
        val req = buildJsonObject { put("m", method); put("p", p) }.toString().encodeToByteArray()
        decode(raw(req) ?: throw CoreError(Err.INTERNAL), out)
    }

    companion object {
        private val NONE = JsonObject(emptyMap())
        private fun place(at: LatLon) = buildJsonObject { put("at", enc(ListSerializer(kotlinx.serialization.serializer<Double>()), at)) }
        private fun <T> enc(s: KSerializer<T>, v: T) = AppJson.encodeToJsonElement(s, v)

        /** Was sich nicht lesen lässt, etwa ein neuer Wert aus einem neueren Kern, ist ein [CoreError] und kein Absturz. */
        fun <T> decode(bytes: ByteArray, out: KSerializer<T>): T = try {
            val o = AppJson.parseToJsonElement(bytes.decodeToString()) as JsonObject
            o["err"]?.let { e ->
                throw CoreError(runCatching { AppJson.decodeFromJsonElement(Err.serializer(), e) }.getOrDefault(Err.INTERNAL))
            }
            AppJson.decodeFromJsonElement(out, o.getValue("ok"))
        } catch (e: CoreError) {
            throw e
        } catch (e: RuntimeException) {
            throw CoreError(Err.INTERNAL)
        }

        private fun connect(root: File): (ByteArray) -> ByteArray? {
            val h = Native.open(root.path)
            return { req -> Native.call(h, req) }
        }
    }
}
