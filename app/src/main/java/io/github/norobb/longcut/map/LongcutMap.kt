package io.github.norobb.longcut.map

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.ui.placeIcon
import io.github.norobb.longcut.ui.Sign
import io.github.norobb.longcut.ui.SignColors
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.sources.GeoJsonSource

/** Kamera der Karte. Aufrufe vor dem Laden werden nachgeholt. */
@Stable
class MapState(start: LatLon, zoom: Double) {
    internal var map: MapLibreMap? = null
        set(m) { field = m; m?.let { pending?.invoke(it) }; pending = null }
    private var pending: ((MapLibreMap) -> Unit)? = {
        it.cameraPosition = CameraPosition.Builder().target(LatLng(start[0], start[1])).zoom(zoom).build()
    }
    /** Von der Bedienung verdeckter Rand in Pixeln: links, oben, rechts, unten. */
    var inset = intArrayOf(0, 0, 0, 0)

    val center: LatLon? get() = map?.cameraPosition?.target?.let { listOf(it.latitude, it.longitude) }

    private fun run(f: (MapLibreMap) -> Unit) { val m = map; if (m != null) f(m) else pending = f }

    fun go(at: LatLon, zoom: Double? = null, bearing: Double? = null, tilt: Double? = null, ms: Int = 700) = run { m ->
        val c = CameraPosition.Builder().target(LatLng(at[0], at[1])).padding(inset.map(Int::toDouble).toDoubleArray())
        zoom?.let(c::zoom); bearing?.let(c::bearing); tilt?.let(c::tilt)
        m.animateCamera(CameraUpdateFactory.newCameraPosition(c.build()), ms.coerceAtLeast(1))
    }

    fun fit(points: List<LatLon>, ms: Int = 900) = run { m ->
        if (points.size < 2) return@run
        val b = LatLngBounds.Builder().includes(points.map { LatLng(it[0], it[1]) }).build()
        // Der Rand gehört hier in die Berechnung des Ausschnitts, nicht zusätzlich in die Kamera.
        m.moveCamera(CameraUpdateFactory.paddingTo(0.0, 0.0, 0.0, 0.0))
        val (l, t, r, u) = inset.toList()
        m.animateCamera(CameraUpdateFactory.newLatLngBounds(b, 0.0, 0.0, l, t, r, u), ms.coerceAtLeast(1))
    }
}

@Composable
fun LongcutMap(
    state: MapState,
    files: List<MapFiles>,
    modifier: Modifier = Modifier,
    routes: List<MapRoute> = emptyList(),
    marks: List<Mark> = emptyList(),
    me: Me? = null,
    onLongPress: (LatLon) -> Unit = {},
    /** Karte wurde von Hand bewegt: Mitführen beenden. */
    onMoved: () -> Unit = {},
) {
    val ctx = LocalContext.current
    val colors = Sign
    val desc = stringResource(R.string.map_desc)
    val lang = LocalConfiguration.current.locales[0].language
    val json = remember(colors, files, lang) { mapStyle(mapColors(colors), files, lang) }
    var style by remember { mutableStateOf<Style?>(null) }
    val press by rememberUpdatedState(onLongPress)
    val moved by rememberUpdatedState(onMoved)
    val view = remember {
        MapView(ctx).apply {
            onCreate(null)
            getMapAsync { m ->
                m.uiSettings.apply { isLogoEnabled = false; isAttributionEnabled = false; isCompassEnabled = false }
                m.setMinZoomPreference(7.0)
                m.addOnMapLongClickListener { press(listOf(it.latitude, it.longitude)); true }
                m.addOnCameraMoveStartedListener { if (it == MapLibreMap.OnCameraMoveStartedListener.REASON_API_GESTURE) moved() }
                state.map = m
            }
        }
    }
    val life = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(life) {
        val o = LifecycleEventObserver { _, e ->
            when (e) {
                Lifecycle.Event.ON_START -> view.onStart()
                Lifecycle.Event.ON_RESUME -> view.onResume()
                Lifecycle.Event.ON_PAUSE -> view.onPause()
                Lifecycle.Event.ON_STOP -> view.onStop()
                else -> {}
            }
        }
        life.addObserver(o)
        onDispose {
            life.removeObserver(o)
            if (life.currentState.isAtLeast(Lifecycle.State.RESUMED)) view.onPause()
            if (life.currentState.isAtLeast(Lifecycle.State.STARTED)) view.onStop()
            state.map = null
            view.onDestroy()
        }
    }
    AndroidView({ view }, modifier.semantics { contentDescription = desc })

    LaunchedEffect(json) {
        style = null
        view.getMapAsync { m ->
            m.setStyle(Style.Builder().fromJson(json)) { s ->
                icons(ctx, colors).forEach { (k, b) -> s.addImage(k, b) }
                style = s
            }
        }
    }
    fun put(id: String, json: String) { style?.getSourceAs<GeoJsonSource>(id)?.setGeoJson(json) }
    LaunchedEffect(style, routes) { put(SRC_ROUTES, routesJson(routes)) }
    LaunchedEffect(style, marks) { put(SRC_PLACES, marksJson(marks)) }
    LaunchedEffect(style, me) { put(SRC_ME, meJson(me)) }
}

private val POI_KINDS = listOf("viewpoint", "beach", "park", "historic", "attraction", "water", "church", "art", "peak", "square", "cafe", "drinking_water", "toilets", "lighthouse", "bench")

/** Bilder für die Karte: Standort, Ziel als Wegweiser und eine Wegmarke je Art von Ort. */
internal fun icons(ctx: Context, c: SignColors): Map<String, Bitmap> {
    val dp = ctx.resources.displayMetrics.density
    fun paint(c: Color, shadow: Boolean = false) = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = c.toArgb(); if (shadow) setShadowLayer(0.01f, 0f, 1.5f, 0x4015181A) }
    fun stroke(c: Color, w: Float) = paint(c).apply { style = Paint.Style.STROKE; strokeWidth = w; strokeJoin = Paint.Join.ROUND; strokeCap = Paint.Cap.ROUND }
    fun bitmap(w: Float, h: Float = w, draw: Canvas.() -> Unit) = Bitmap.createBitmap((w * dp).toInt(), (h * dp).toInt(), Bitmap.Config.ARGB_8888).also { Canvas(it).apply { scale(dp, dp) }.draw() }
    fun poly(vararg p: Float) = Path().apply { moveTo(p[0], p[1]); for (i in 2 until p.size step 2) lineTo(p[i], p[i + 1]); close() }
    fun Canvas.icon(res: Int, x: Float, y: Float, size: Float, c: Color) = ctx.getDrawable(res)!!.mutate().run {
        setTint(c.toArgb()); setBounds((x - size / 2).toInt(), (y - size / 2).toInt(), (x + size / 2).toInt(), (y + size / 2).toInt()); draw(this@icon)
    }
    fun dot(dir: Boolean) = bitmap(56f) {
        if (dir) poly(28f, 2f, 40f, 19f, 28f, 13f, 16f, 19f).let { drawPath(it, paint(c.water)); drawPath(it, stroke(c.water, 2f)) }
        drawCircle(28f, 28f, 13f, paint(c.sheet, true)); drawCircle(28f, 28f, 9.5f, paint(c.water))
    }
    val mark = poly(18f, 3f, 33f, 18f, 18f, 33f, 3f, 18f)
    fun poi(kind: String, passed: Boolean) = bitmap(36f) {
        val bg = if (passed) c.blaze else c.sheet
        drawPath(mark, paint(bg, true).apply { style = Paint.Style.FILL_AND_STROKE; strokeWidth = 3f; strokeJoin = Paint.Join.ROUND })
        drawPath(mark, stroke(c.ink, 1.8f)); icon(placeIcon(kind), 18f, 18f, 17f, if (passed) c.onBlaze else c.ink)
    }
    return POI_KINDS.flatMap { listOf("poi-$it" to poi(it, false), "poi-$it-done" to poi(it, true)) }.toMap() + mapOf(
        "me" to dot(false),
        "me-dir" to dot(true),
        "start" to bitmap(22f) { drawRoundRect(4f, 4f, 18f, 18f, 3f, 3f, paint(c.sheet)); drawRoundRect(4f, 4f, 18f, 18f, 3f, 3f, stroke(c.ink, 3f)) },
        // Kleiner Wegweiser: der Pfosten steht genau auf dem Ziel (Bildmitte unten).
        "pin" to bitmap(64f, 54f) {
            drawRoundRect(29.5f, 4f, 34.5f, 54f, 1.5f, 1.5f, paint(c.ink))
            val plate = poly(14f, 10f, 48f, 10f, 57f, 21f, 48f, 32f, 14f, 32f)
            drawPath(plate, paint(c.blaze).apply { style = Paint.Style.FILL_AND_STROKE; strokeWidth = 4f; strokeJoin = Paint.Join.ROUND })
            drawPath(poly(31f, 14f, 38f, 21f, 31f, 28f, 24f, 21f), paint(c.onBlaze))
        },
    )
}
