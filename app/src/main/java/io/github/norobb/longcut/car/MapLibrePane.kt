package io.github.norobb.longcut.car

import android.content.Context
import android.graphics.Rect
import android.os.SystemClock
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import androidx.compose.ui.graphics.toArgb
import io.github.norobb.longcut.App
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Fix
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.data.fixes
import io.github.norobb.longcut.data.mapFiles
import io.github.norobb.longcut.data.Vehicle
import io.github.norobb.longcut.data.VehicleColour
import io.github.norobb.longcut.map.MapFiles
import io.github.norobb.longcut.map.MapRoute
import io.github.norobb.longcut.map.Shown
import io.github.norobb.longcut.map.tileBounds
import io.github.norobb.longcut.map.Mark
import io.github.norobb.longcut.map.Me
import io.github.norobb.longcut.map.SRC_ME
import io.github.norobb.longcut.map.SRC_PLACES
import io.github.norobb.longcut.map.SRC_ROUTES
import io.github.norobb.longcut.map.VEHICLE
import io.github.norobb.longcut.map.vehicleBitmap
import io.github.norobb.longcut.map.vehicleColor
import io.github.norobb.longcut.map.icons
import io.github.norobb.longcut.map.mapColors
import io.github.norobb.longcut.map.mapStyle
import io.github.norobb.longcut.map.marksJson
import io.github.norobb.longcut.map.meJson
import io.github.norobb.longcut.map.routesJson
import io.github.norobb.longcut.nav.GuideState
import io.github.norobb.longcut.ui.Day
import io.github.norobb.longcut.ui.Night
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapLibreMapOptions
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import kotlin.math.log2
import org.maplibre.android.style.sources.GeoJsonSource

/** Dieselbe Karte wie auf dem Handy: gleicher Stil, gleiche Quellen. */
class MapLibrePane(private val ctx: Context) : MapPane {
    private val scope = MainScope()
    private val app = ctx.applicationContext as App
    private var map: MapLibreMap? = null
    private var style: Style? = null
    private var files: List<MapFiles>? = null
    private val net = Shown()
    private var dark = false
    private var state: GuideState? = null
    private var area = Rect()
    private var preview = emptyList<Route>()
    /** Own position while nothing is being driven. */
    private var here: Fix? = null
    /** The vehicle image the style holds. */
    private var vehicle: Pair<Vehicle, VehicleColour>? = null
    /** The camera has been put behind the car once; from then on a zoom of one's own stays. */
    private var driving = false
    /** So lange bleibt die Karte, wo sie von Hand hingeschoben wurde. */
    private var heldUntil = 0L

    // TextureView: Eine SurfaceView bliebe auf einem virtuellen Display leer.
    private val mapView = MapView(ctx, MapLibreMapOptions.createFromAttributes(ctx).textureMode(true))
    private val credit = TextView(ctx).apply {
        setText(R.string.map_credit)
        textSize = 12f
    }
    override val view: View = FrameLayout(ctx).apply {
        addView(mapView)
        addView(credit, FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM or Gravity.START))
    }

    init {
        mapView.onCreate(null)
        mapView.onStart()
        mapView.onResume()
        mapView.getMapAsync { m ->
            m.uiSettings.apply { isLogoEnabled = false; isAttributionEnabled = false; isCompassEnabled = false }
            map = m
            m.addOnCameraIdleListener { coverage(m) }
            load()
        }
        scope.launch {
            files = try { mapFiles(ctx, app.core.reload()) } catch (_: CoreError) { emptyList() }
            load()
        }
        scope.launch {
            fixes(ctx, 2_000).collect {
                here = it
                if (state == null) draw()
            }
        }
    }

    override fun style(dark: Boolean) {
        this.dark = dark
        val c = if (dark) Night else Day
        credit.setTextColor(c.ink.toArgb())
        credit.setBackgroundColor(c.ground.toArgb())
        load()
    }

    private fun coverage(m: MapLibreMap) {
        net.look(m)
        net.solid(m, state != null)
        credit.text = if (net.wanted) "OpenFreeMap © OpenMapTiles Data from OpenStreetMap" else ctx.getString(R.string.map_credit)
    }

    private fun load() {
        val m = map ?: return
        val maps = files ?: return
        val colors = if (dark) Night else Day
        style = null
        net.allowed = app.store.settings().onlineMap
        net.boxes = maps.mapNotNull { tileBounds(it.map) }
        m.setStyle(Style.Builder().fromJson(mapStyle(mapColors(colors), maps, ctx.resources.configuration.locales[0].language, net.allowed, net.boxes))) { s ->
            icons(ctx, colors).forEach { (k, b) -> s.addImage(k, b) }
            style = s
            net.loaded(s)
            coverage(m)
            vehicle = null
            draw()
        }
    }

    override fun show(state: GuideState?, area: Rect, preview: List<Route>) {
        this.state = state
        this.preview = preview
        this.area = Rect(area)
        (credit.layoutParams as FrameLayout.LayoutParams).apply {
            leftMargin = area.left
            bottomMargin = (view.height - area.bottom).coerceAtLeast(0)
        }
        credit.requestLayout()
        draw()
    }

    override fun scroll(dx: Float, dy: Float) = byHand { it.scrollBy(-dx, -dy) }

    override fun zoom(factor: Float) = byHand { if (factor > 0) it.moveCamera(CameraUpdateFactory.zoomBy(log2(factor.toDouble()))) }

    private fun byHand(move: (MapLibreMap) -> Unit) {
        val m = map ?: return
        heldUntil = SystemClock.elapsedRealtime() + 10_000
        move(m)
    }

    private fun draw() {
        val m = map ?: return
        val s = style ?: return
        fun put(id: String, json: String) { s.getSourceAs<GeoJsonSource>(id)?.setGeoJson(json) }
        val set = app.store.settings()
        if (net.allowed != set.onlineMap) return load()
        if (vehicle != set.vehicle to set.vehicleColour) {
            vehicle = set.vehicle to set.vehicleColour
            val colors = if (dark) Night else Day
            s.addImage(VEHICLE, vehicleBitmap(ctx.resources.displayMetrics.density, set.vehicle, vehicleColor(set.vehicleColour, colors), colors))
        }
        val g = state ?: run {
            driving = false
            put(SRC_ROUTES, routesJson(preview.mapIndexed { i, r -> MapRoute(r, i == 0) }))
            put(SRC_PLACES, marksJson(listOfNotNull(preview.firstOrNull()?.let { Mark(it.line.last(), "pin", pin = true) })))
            put(SRC_ME, meJson(here?.let { Me(it.at, it.acc, it.bearing) }))
            overview(m)
            return
        }
        val route = g.session.route
        val v = g.view
        put(SRC_ROUTES, routesJson(listOf(MapRoute(route, true, from = v?.state?.m ?: 0.0))))
        put(SRC_PLACES, marksJson(route.pois.map { Mark(it.at, "poi-${it.kind}", it.name) } + Mark(route.line.last(), "pin", pin = true)))
        // Neben der Route zählt der gemessene Punkt, nicht der auf der Linie.
        val at = v?.let { if (g.aside) g.fix?.at ?: it.at else it.at } ?: route.line.first()
        put(SRC_ME, meJson(v?.let { Me(at, g.fix?.acc ?: 0.0, g.heading, g.session.profile == Profile.CAR) }))
        if (SystemClock.elapsedRealtime() < heldUntil) return
        // Der Standort liegt im unteren Drittel des freien Ausschnitts.
        // North up, the way may lead anywhere: then it stays in the middle.
        val padding = insets(if (set.headingUp) area.height() / 3.0 else 0.0)
        val zoom = if (set.autoZoom || !driving) 16.0 else m.cameraPosition.zoom
        driving = true
        m.cameraPosition = CameraPosition.Builder().target(LatLng(at[0], at[1])).zoom(zoom).tilt(if (set.mapTilt) 40.0 else 0.0)
            .bearing(if (set.headingUp) g.heading else 0.0).padding(padding).build()
    }

    private fun insets(top: Double = 0.0) = doubleArrayOf(
        area.left.toDouble(), area.top + top,
        (view.width - area.right).coerceAtLeast(0).toDouble(), (view.height - area.bottom).coerceAtLeast(0).toDouble(),
    )

    /** North up: all previewed routes, else the own position. */
    private fun overview(m: MapLibreMap) {
        if (SystemClock.elapsedRealtime() < heldUntil) return
        val points = preview.flatMap { r -> r.line.map { LatLng(it[0], it[1]) } }
        val flat = CameraPosition.Builder().tilt(0.0).bearing(0.0)
        if (points.size > 1 && view.width > 0) {
            val (l, t, r, b) = insets().map { it.toInt() + 40 }
            m.cameraPosition = flat.padding(doubleArrayOf(0.0, 0.0, 0.0, 0.0)).build()
            m.moveCamera(CameraUpdateFactory.newLatLngBounds(LatLngBounds.Builder().includes(points).build(), l, t, r, b))
        } else here?.let { m.cameraPosition = flat.target(LatLng(it.at[0], it.at[1])).zoom(15.0).padding(insets()).build() }
    }

    override fun close() {
        scope.cancel()
        map = null
        style = null
        mapView.onPause()
        mapView.onStop()
        mapView.onDestroy()
    }
}
