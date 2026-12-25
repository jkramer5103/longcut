package app.umweg.map

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialShapes
import androidx.compose.material3.MaterialTheme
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
import androidx.graphics.shapes.toPath
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import app.umweg.R
import app.umweg.core.LatLon
import app.umweg.ui.placeIcon
import app.umweg.ui.routeColors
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

    private fun run(f: (MapLibreMap) -> Unit) { map?.let(f) ?: run { pending = f } }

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
fun UmwegMap(
    state: MapState,
    files: List<MapFiles>,
    modifier: Modifier = Modifier,
    routes: List<MapRoute> = emptyList(),
    marks: List<Mark> = emptyList(),
    me: Me? = null,
    dark: Boolean = isSystemInDarkTheme(),
    onLongPress: (LatLon) -> Unit = {},
    /** Karte wurde von Hand bewegt: Mitführen beenden. */
    onMoved: () -> Unit = {},
) {
    val ctx = LocalContext.current
    val scheme = MaterialTheme.colorScheme
    val desc = stringResource(R.string.map_desc)
    val lang = LocalConfiguration.current.locales[0].language
    val json = remember(scheme, files, lang, dark) { mapStyle(mapColors(scheme), routeColors(dark), files, lang) }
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
                icons(ctx, scheme.primary, scheme.onPrimary, scheme.surface, scheme.onSurface, scheme.tertiary, scheme.onTertiary).forEach { (k, b) -> s.addImage(k, b) }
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

/** Bilder für die Karte: Standort, Zielnadel, Startpunkt und ein Symbol je Art von Ort. */
private fun icons(ctx: Context, primary: Color, onPrimary: Color, surface: Color, onSurface: Color, accent: Color, onAccent: Color): Map<String, Bitmap> {
    val dp = ctx.resources.displayMetrics.density
    fun paint(c: Color) = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = c.toArgb() }
    fun bitmap(w: Float, h: Float = w, draw: Canvas.() -> Unit) = Bitmap.createBitmap((w * dp).toInt(), (h * dp).toInt(), Bitmap.Config.ARGB_8888).also { Canvas(it).apply { scale(dp, dp) }.draw() }
    fun Canvas.shape(p: androidx.graphics.shapes.RoundedPolygon, x: Float, y: Float, size: Float, c: Color) =
        drawPath(p.toPath(Path()).apply { transform(Matrix().apply { setScale(size, size); postTranslate(x - size / 2, y - size / 2) }) }, paint(c).apply { setShadowLayer(2f, 0f, 1f, 0x40000000) })
    fun Canvas.icon(res: Int, x: Float, y: Float, size: Float, c: Color) = ctx.getDrawable(res)!!.mutate().run {
        setTint(c.toArgb()); setBounds((x - size / 2).toInt(), (y - size / 2).toInt(), (x + size / 2).toInt(), (y + size / 2).toInt()); draw(this@icon)
    }
    fun dot(dir: Boolean) = bitmap(56f) {
        if (dir) drawPath(Path().apply { moveTo(28f, 3f); lineTo(40f, 20f); quadTo(28f, 12f, 16f, 20f); close() }, paint(primary))
        drawCircle(28f, 28f, 13f, paint(Color.White).apply { setShadowLayer(3f, 0f, 1f, 0x60000000) })
        drawCircle(28f, 28f, 9.5f, paint(primary))
    }
    return POI_KINDS.associate { k -> "poi-$k" to bitmap(32f) { shape(MaterialShapes.Cookie7Sided, 16f, 16f, 27f, surface); icon(placeIcon(k), 16f, 16f, 16f, onSurface) } } + mapOf(
        "me" to dot(false),
        "me-dir" to dot(true),
        "start" to bitmap(24f) { drawCircle(12f, 12f, 9f, paint(Color.White).apply { setShadowLayer(2f, 0f, 1f, 0x50000000) }); drawCircle(12f, 12f, 5.5f, paint(onSurface)) },
        "pin" to bitmap(48f, 58f) {
            drawPath(Path().apply { moveTo(15f, 38f); lineTo(24f, 55f); lineTo(33f, 38f); close() }, paint(accent))
            shape(MaterialShapes.Cookie9Sided, 24f, 23f, 42f, accent)
            icon(R.drawable.ic_t_arrive, 24f, 23f, 22f, onAccent)
        },
    )
}
