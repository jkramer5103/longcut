package app.umweg.core

import java.io.File
import kotlin.math.cos
import kotlin.math.hypot
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.*

/** Attrappe mit festen Beispielrouten, solange `libumweg.so` fehlt. Entfällt danach ersatzlos. */
class Fake(private val root: File) : (ByteArray) -> ByteArray? {
    private val nav = arrayOfNulls<Route>(1)
    private var state = NavState()

    override fun invoke(req: ByteArray): ByteArray {
        val o = AppJson.parseToJsonElement(req.decodeToString()).jsonObject
        val p = o.getValue("p").jsonObject
        val ok: JsonElement = when (o.getValue("m").jsonPrimitive.content) {
            "regions", "reload" -> enc(ListSerializer(Meta.serializer()), METAS.filter { File(root, it.id).isDirectory })
            "route" -> {
                Thread.sleep(900)
                val r = AppJson.decodeFromJsonElement(RouteReq.serializer(), p)
                if (dist(r.from, r.to) < 30) return """{"err":"too_close"}""".encodeToByteArray()
                if (dist(r.from, r.to) > 40_000) return """{"err":"too_far"}""".encodeToByteArray()
                val all = listOf("scenic", "balanced", "direct").map(ROUTES::getValue)
                enc(Routes.serializer(), Routes(all.filter { r.only == null || it.kind == r.only }, 0.01, 900.0, "denia"))
            }
            "round" -> { Thread.sleep(900); enc(Routes.serializer(), Routes(listOf(ROUTES.getValue("round")), 0.02, 900.0, "denia")) }
            "search" -> {
                val r = AppJson.decodeFromJsonElement(SearchReq.serializer(), p)
                enc(ListSerializer(Hit.serializer()), HITS.filter { r.q.lowercase() in it.name.lowercase() || it.kind == r.q.lowercase() }.map { h -> h.copy(distM = r.near?.let { dist(it, h.at) }) })
            }
            "reverse" -> enc(Hit.serializer(), HITS.minBy { dist(it.at, p.getValue("at").jsonArray.map { x -> x.jsonPrimitive.double }) })
            "sun" -> buildJsonObject { put("az", 220.0); put("alt", 18.0); put("sunset", p.getValue("time").jsonPrimitive.long / 86400 * 86400 + 60_000) }
            "nav_start" -> {
                nav[0] = AppJson.decodeFromJsonElement(Route.serializer(), p.getValue("route"))
                state = p["state"]?.let { AppJson.decodeFromJsonElement(NavState.serializer(), it) } ?: NavState(started = System.currentTimeMillis())
                enc(NavView.serializer(), view(0.0, emptyList()))
            }
            "nav_fix" -> {
                val f = AppJson.decodeFromJsonElement(Fix.serializer(), p)
                val r = nav[0] ?: return """{"err":"bad_request"}""".encodeToByteArray()
                val at = along(r.line)
                val i = r.line.indices.minBy { dist(r.line[it], f.at) + if (at[it] < state.m - 20) 1e6 else 0.0 }
                val off = dist(r.line[i], f.at)
                val ev = mutableListOf<NavEvent>()
                if (off < 60) state = state.copy(m = at[i], walkedM = at[i])
                val s = r.steps.indexOfFirst { it.m > state.m }.let { if (it < 0) r.steps.lastIndex else it }
                val d = r.steps[s].m - state.m
                val stage = if (d < 20) 2 else if (d < 120) 1 else 0
                if (stage > 0 && (state.saidStep != s || state.saidStage < stage)) {
                    ev += NavEvent.TurnAhead(s, stage, d); state = state.copy(saidStep = s, saidStage = stage)
                }
                if (at.last() - state.m < 15 && !state.arrived) { ev += NavEvent.Arrived; state = state.copy(arrived = true) }
                if (off >= 60 && state.offSince == null) { ev += NavEvent.OffRoute; state = state.copy(offSince = f.t) }
                if (off < 60 && state.offSince != null) { ev += NavEvent.BackOnRoute; state = state.copy(offSince = null) }
                enc(NavView.serializer(), view(off, ev))
            }
            else -> JsonNull
        }
        return buildJsonObject { put("ok", ok) }.toString().encodeToByteArray()
    }

    private fun view(off: Double, ev: List<NavEvent>): NavView {
        val r = nav[0]!!
        val at = along(r.line)
        val i = at.indexOfLast { it <= state.m }.coerceIn(0, r.line.size - 2)
        val (a, b) = r.line[i] to r.line[i + 1]
        val s = r.steps.indexOfFirst { it.m > state.m }.let { if (it < 0) r.steps.lastIndex else it }
        val left = at.last() - state.m
        val brg = (Math.toDegrees(kotlin.math.atan2((b[1] - a[1]) * cos(Math.toRadians(a[0])), b[0] - a[0])) + 360) % 360
        return NavView(a, brg, off >= 60, off, s, r.steps[s].m - state.m, left, left / 1.3, ev, state)
    }

    companion object {
        private fun <T> enc(s: kotlinx.serialization.KSerializer<T>, v: T) = AppJson.encodeToJsonElement(s, v)
        private fun dist(a: LatLon, b: LatLon) = hypot(a[0] - b[0], (a[1] - b[1]) * cos(Math.toRadians(a[0]))) * 111_195
        private fun along(l: List<LatLon>) = l.zipWithNext(::dist).runningFold(0.0, Double::plus)

        val METAS = listOf(
            Meta("denia", "Dénia", "ES", listOf(38.50, -0.30, 39.02, 0.26), "2026-12-24", listOf("© OpenStreetMap contributors")),
            Meta("hamburg", "Hamburg", "DE", listOf(53.36, 9.55, 53.80, 10.42), "2026-12-24", listOf("© OpenStreetMap contributors")),
        )
        val ROUTES: Map<String, Route> by lazy {
            val s = Fake::class.java.classLoader!!.getResource("fake/routes.json")!!.readText()
            AppJson.decodeFromString(MapSerializer(String.serializer(), Route.serializer()), s)
        }
        val HITS = listOf(
            Hit("Platja de la Marineta Cassiana", "Dénia", "beach", listOf(38.8335, 0.1185)),
            Hit("Castell de Dénia", "Dénia", "historic", listOf(38.8436, 0.1108)),
            Hit("Estació de Dénia", "Dénia", "station", listOf(38.8420, 0.1036)),
            Hit("Carrer del Marqués de Campo", "Dénia", "street", listOf(38.8415, 0.1085)),
            Hit("Mercat Municipal", "Dénia", "shop", listOf(38.8401, 0.1052)),
            Hit("Cova Tallada", "Xàbia", "attraction", listOf(38.8180, 0.1660)),
            Hit("Planten un Blomen", "Hamburg", "park", listOf(53.5608, 9.9830)),
        )
    }
}
