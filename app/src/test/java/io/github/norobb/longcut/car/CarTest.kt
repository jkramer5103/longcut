package io.github.norobb.longcut.car

import android.Manifest
import android.app.Notification
import android.content.Context
import android.content.Intent
import android.graphics.Rect
import android.graphics.SurfaceTexture
import android.net.Uri
import android.view.Surface
import android.view.View
import androidx.car.app.AppManager
import androidx.car.app.Screen
import androidx.car.app.SurfaceContainer
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.MessageTemplate
import androidx.car.app.model.Row
import androidx.car.app.model.SearchTemplate
import androidx.car.app.model.Template
import androidx.car.app.navigation.model.MapWithContentTemplate
import androidx.car.app.navigation.model.Maneuver
import androidx.car.app.navigation.model.MessageInfo
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.navigation.model.RoutingInfo
import androidx.car.app.notification.CarAppExtender
import androidx.car.app.testing.SessionController
import androidx.car.app.testing.TestCarContext
import androidx.car.app.testing.TestScreenManager
import androidx.car.app.testing.navigation.TestNavigationManager
import androidx.lifecycle.Lifecycle
import io.github.norobb.longcut.App
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Err
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.NavView
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.data.OnlineHit
import io.github.norobb.longcut.data.Source
import io.github.norobb.longcut.data.Spot
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.Step
import io.github.norobb.longcut.core.Turn
import io.github.norobb.longcut.live.AlertStage
import io.github.norobb.longcut.live.CameraAlert
import io.github.norobb.longcut.live.CameraDirection
import io.github.norobb.longcut.live.CameraKind
import io.github.norobb.longcut.live.CameraPoint
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.nav.GuideService
import io.github.norobb.longcut.nav.instruction
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.nav.GuideState
import io.github.norobb.longcut.nav.Offer
import org.junit.After
import org.maplibre.android.MapLibre
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import java.time.Duration

private val HERE = listOf(38.84, 0.10)
private val PLACE = Hit("Castell de Dénia", "Dénia", "historic", listOf(38.8436, 0.1108))

private fun route(kind: Kind, min: Int, steps: List<Step> = listOf(Step(0, 0.0, Turn.LEFT, "Carrer de la Mar"))) =
    Route(kind, min * 60.0, min * 80.0, 0.0, 0.0, 50.0, listOf(HERE, PLACE.at), emptyList(), steps = steps)

private class Trips(var at: LatLon? = HERE, var fail: Err? = null) : CarTrips {
    var region = true
    var web = emptyList<OnlineHit>()
    override suspend fun online(text: String, local: List<Hit>) = web
    override suspend fun hasRegion() = region
    override suspend fun here() = at
    override suspend fun search(text: String, near: LatLon?): List<Hit> {
        fail?.let { throw CoreError(it) }
        return listOf(PLACE).filter { text in it.name }
    }
    override suspend fun routes(from: LatLon, to: Hit?, roundMin: Int?): List<Route> {
        fail?.let { throw CoreError(it) }
        return if (to == null) listOf(route(Kind.ROUND, roundMin!!)) else listOf(route(Kind.DIRECT, 10), route(Kind.SCENIC, 18), route(Kind.BALANCED, 13))
    }
}

private class Pane(ctx: Context) : MapPane {
    override val view = View(ctx)
    var closed = false
    var dark: Boolean? = null
    var shown: GuideState? = null
    var preview = emptyList<Route>()
    override fun show(state: GuideState?, area: Rect, preview: List<Route>) { shown = state; this.preview = preview }
    override fun style(dark: Boolean) { this.dark = dark }
    override fun scroll(dx: Float, dy: Float) {}
    override fun zoom(factor: Float) {}
    override fun close() { closed = true }
}

/** Die App startet MapLibre; dessen native Bibliothek gibt es in der JVM nicht. */
@Implements(MapLibre::class)
class NoMapLibre {
    companion object {
        @JvmStatic @Implementation fun getInstance(context: Context): MapLibre? = null
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], shadows = [NoMapLibre::class], instrumentedPackages = ["org.maplibre.android"])
class CarTest {
    private val app = RuntimeEnvironment.getApplication() as App
    private val car = TestCarContext.createCarContext(app)
    private val trips = Trips()
    private val panes = mutableListOf<Pane>()
    private lateinit var controller: SessionController
    private lateinit var session: LongcutCarSession

    private val screens get() = car.getCarService(TestScreenManager::class.java)
    private val top: Screen get() = screens.top

    private fun idle() = shadowOf(android.os.Looper.getMainLooper()).idleFor(Duration.ofSeconds(1))

    private fun connect(intent: Intent = Intent()): SessionController {
        session = LongcutCarSession(trips) { Pane(it).also(panes::add) }
        // Die Bildschirme hängen am CarContext; dessen Lebenszyklus schiebt SessionController nicht mit.
        car.lifecycleOwner.registry.currentState = Lifecycle.State.RESUMED
        controller = SessionController(session, car, intent).moveToState(Lifecycle.State.RESUMED)
        idle()
        return controller
    }

    @Before fun setUp() {
        shadowOf(app).grantPermissions(Manifest.permission.ACCESS_FINE_LOCATION)
        // Macht sonst der Handschlag mit dem Host.
        car.updateHandshakeInfo(androidx.car.app.HandshakeInfo("test", 5))
        Guide.state.value = null
        Guide.finished.value = null
        Guide.simulating = false
        carPreview.value = emptyList()
        Spot.entries.forEach { app.store.setSpot(it, null) }
        app.store.favourites().forEach { app.store.setFavourite(it.at, null) }
        app.store.clearRecents()
        app.store.save(null as io.github.norobb.longcut.data.Session?)
    }

    @After fun tearDown() {
        if (::controller.isInitialized) controller.moveToState(Lifecycle.State.DESTROYED)
        Guide.state.value = null
    }

    private fun text(res: Int) = app.getString(res)
    private fun rows(t: Template): List<Row> {
        val l = ((t as? MapWithContentTemplate)?.contentTemplate ?: t) as ListTemplate
        return (l.singleList?.items ?: l.sectionedLists.flatMap { it.itemList.items }).map { it as Row }
    }
    private fun click(row: Row) { row.onClickDelegate!!.sendClick(object : androidx.car.app.OnDoneCallback {}); idle() }
    private fun template() = top.onGetTemplate()

    @Test fun `start shows recents and round trips`() {
        app.store.remember(PLACE)
        connect()
        val t = template() as ListTemplate
        assertEquals(listOf(PLACE.name, "30 minutes", "60 minutes", "90 minutes"), rows(t).map { it.title.toString() })
        assertNotNull(t.actionStrip)
    }

    @Test fun `without location permission the start asks for it`() {
        shadowOf(app).denyPermissions(Manifest.permission.ACCESS_FINE_LOCATION)
        connect()
        assertEquals("${text(R.string.home_ask)} ${text(R.string.car_phone_safe)}", (template() as MessageTemplate).message.toString())
        session.onNewIntent(Intent(androidx.car.app.CarContext.ACTION_NAVIGATE, Uri.parse("geo:38.8436,0.1108")))
        assertTrue(template() is MessageTemplate)
    }

    @Test fun `search lists hits and opens the route choice`() {
        connect()
        screens.push(CarSearchScreen(car, trips))
        (template() as SearchTemplate).searchCallbackDelegate.sendSearchTextChanged("Castell", object : androidx.car.app.OnDoneCallback {})
        idle()
        val hit = (template() as SearchTemplate).itemList!!.items.single() as Row
        click(hit)
        assertTrue(top is CarRouteScreen)
        assertEquals(PLACE, app.store.recents().single())
    }

    @Test fun `route choice shows the three ways with extra time`() {
        connect()
        screens.push(CarRouteScreen(car, trips, PLACE))
        idle()
        val rows = rows(template())
        assertEquals(listOf("Most scenic", "Balanced", "Direct"), rows.map { it.title.toString() })
        assertEquals(listOf("+8\u00A0min", "+3\u00A0min"), rows.dropLast(1).map { it.texts[1].toString() })
        assertEquals(1, rows.last().texts.size)
    }

    @Test fun `route errors are told and can be retried`() {
        trips.fail = Err.OUTSIDE_REGION
        connect()
        screens.push(CarRouteScreen(car, trips, PLACE))
        idle()
        assertEquals(text(R.string.err_outside), (template() as MessageTemplate).message.toString())
        trips.fail = null
        trips.at = null
        screens.push(CarRouteScreen(car, trips, null, 30))
        idle()
        assertEquals(text(R.string.route_no_location), (template() as MessageTemplate).message.toString())
    }

    @Test fun `picking a way starts the one shared guidance`() {
        connect()
        screens.push(CarRouteScreen(car, trips, PLACE))
        idle()
        click(rows(template()).first())
        assertTrue(top is CarGuideScreen)
        assertEquals(Kind.SCENIC, Guide.state.value!!.session.route.kind)
        val navigation = car.getCarService(TestNavigationManager::class.java)
        assertEquals(1, navigation.navigationStartedCount)

        Guide.state.value = Guide.state.value!!.copy(view = NavView(HERE, 0.0, step = 0, stepDistM = 40.0, leftM = 1500.0, leftS = 600.0))
        idle()
        val info = (template() as NavigationTemplate).navigationInfo as RoutingInfo
        // Robolectric läuft als en-US, also in Fuß.
        assertEquals(130.0, info.currentDistance!!.displayDistance, 0.0)
        assertEquals(Maneuver.TYPE_TURN_NORMAL_LEFT, info.currentStep!!.maneuver!!.type)
        assertEquals(PLACE.name, navigation.tripsSent.last().destinations.single().name.toString())

        Guide.state.value = Guide.state.value!!.copy(view = Guide.state.value!!.view!!.copy(offRoute = true))
        assertTrue((template() as NavigationTemplate).navigationInfo is MessageInfo)
    }

    @Test fun `a second turn close behind is shown too`() {
        connect()
        fun next(gap: Double): androidx.car.app.navigation.model.Step? {
            val steps = listOf(Step(0, 0.0, Turn.LEFT, "A"), Step(1, gap, Turn.RIGHT, "B"), Step(1, 5000.0, Turn.ARRIVE))
            val session = io.github.norobb.longcut.data.Session(route(Kind.DIRECT, 10, steps), io.github.norobb.longcut.core.Profile.CAR, PLACE, null, 1)
            val s = GuideState(session, view = NavView(HERE, 0.0, step = 0, stepDistM = 40.0, leftM = 1500.0, leftS = 600.0))
            return (guideTemplate(car, s).navigationInfo as RoutingInfo).nextStep
        }
        assertEquals(Maneuver.TYPE_TURN_NORMAL_RIGHT, next(20.0)!!.maneuver!!.type)
        assertNull(next(2000.0))
    }

    @Test fun `in a tunnel the turn stays, without any position it does not`() {
        connect()
        val session = io.github.norobb.longcut.data.Session(route(Kind.DIRECT, 10), io.github.norobb.longcut.core.Profile.CAR, PLACE, null, 1)
        val s = GuideState(session, view = NavView(HERE, 0.0, step = 0, stepDistM = 40.0, leftM = 1500.0, leftS = 600.0), weakGps = true)
        assertTrue(guideTemplate(car, s.copy(coasting = true)).navigationInfo is RoutingInfo)
        assertTrue(guideTemplate(car, s).navigationInfo is MessageInfo)
    }

    @Test fun `guidance from the phone appears and ends in the car`() {
        connect()
        Guide.state.value = GuideState(io.github.norobb.longcut.data.Session(route(Kind.ROUND, 30), app.store.settings().profile, null, null, 1))
        idle()
        assertTrue(top is CarGuideScreen)
        (template() as NavigationTemplate).actionStrip!!.actions.single().let { a ->
            a.onClickDelegate!!.sendClick(object : androidx.car.app.OnDoneCallback {})
        }
        idle()
        assertNull(Guide.state.value)
        assertTrue(top is CarHomeScreen)
        assertEquals(1, car.getCarService(TestNavigationManager::class.java).navigationEndedCount)
    }

    @Test fun `camera and detour are shown once and taken back`() {
        connect()
        val s = GuideState(io.github.norobb.longcut.data.Session(route(Kind.ROUND, 30), app.store.settings().profile, null, null, 1))
        val camera = CameraPoint("a", 500.0, 50, CameraKind.Fixed, CameraDirection.Both)
        val far = CameraAlert(camera, 300.0, AlertStage.Early, speeding = false, playTone = false)
        val shown = car.getCarService(androidx.car.app.testing.TestAppManager::class.java)
        // Stufe 8 nimmt den Hinweis des Autos, Stufe 4 kennt nur die kurze Meldung.
        for (level in listOf(8, 4)) {
            car.updateHandshakeInfo(androidx.car.app.HandshakeInfo("test", level))
            shown.reset()
            val alerts = CarAlerts(car)
            alerts.follow(s.copy(alert = far))
            alerts.follow(s.copy(alert = far.copy(distanceM = 100.0, stage = AlertStage.Near)))
            alerts.follow(s.copy(offer = Offer(300, false)))
            alerts.follow(s)
            assertEquals(if (level < 5) 2 else 0, shown.toastsShown.size)
        }
    }

    @Test fun `roundabouts with and without exit build`() {
        connect()
        maneuver(car, Step(0, 0.0, Turn.ROUNDABOUT))
        maneuver(car, Step(0, 0.0, Turn.ROUNDABOUT, exit = 2))
        Turn.entries.forEach { maneuver(car, Step(0, 0.0, it)) }
    }

    @Test fun `geo target opens the route choice, text opens the search`() {
        connect()
        session.onNewIntent(Intent(androidx.car.app.CarContext.ACTION_NAVIGATE, Uri.parse("geo:38.8436,0.1108")))
        assertTrue(top is CarRouteScreen)
        session.onNewIntent(Intent(androidx.car.app.CarContext.ACTION_NAVIGATE, Uri.parse("geo:0,0?q=Castell")))
        assertTrue(top is CarSearchScreen)
    }

    @Test fun `resize, disconnect and reconnect close every map`() {
        connect()
        val surface = Surface(SurfaceTexture(0))
        val callback = car.getCarService(androidx.car.app.testing.TestAppManager::class.java).surfaceCallback as CarMapSurface
        callback.onSurfaceAvailable(SurfaceContainer(surface, 800, 480, 160))
        callback.onSurfaceAvailable(SurfaceContainer(surface, 1280, 720, 200))
        assertEquals(listOf(true, false), panes.map { it.closed })
        controller.moveToState(Lifecycle.State.DESTROYED)
        assertTrue(panes.all { it.closed })
        assertNull(callback.shown)

        connect()
        val again = car.getCarService(androidx.car.app.testing.TestAppManager::class.java).surfaceCallback as CarMapSurface
        val next = SurfaceContainer(surface, 800, 480, 160)
        again.onSurfaceAvailable(next)
        again.onSurfaceDestroyed(next)
        assertTrue(panes.all { it.closed })
    }

    @Test fun `disconnecting leaves guidance running on the phone`() {
        Guide.state.value = GuideState(io.github.norobb.longcut.data.Session(route(Kind.SCENIC, 18), app.store.settings().profile, PLACE, null, 1))
        connect()
        controller.moveToState(Lifecycle.State.DESTROYED)
        assertNotNull(Guide.state.value)
        assertEquals(1, car.getCarService(TestNavigationManager::class.java).navigationEndedCount)
    }

    @Test fun `without a region the start says so until one is there`() {
        trips.region = false
        connect()
        assertEquals("${text(R.string.home_no_region)} ${text(R.string.car_phone_safe)}", (template() as MessageTemplate).message.toString())
        trips.region = true
        (template() as MessageTemplate).actions.single().onClickDelegate!!.sendClick(object : androidx.car.app.OnDoneCallback {})
        idle()
        assertTrue(template() is ListTemplate)
    }

    @Test fun `newer hosts show home and routes over the map`() {
        car.updateHandshakeInfo(androidx.car.app.HandshakeInfo("test", 7))
        app.store.setSpot(Spot.HOME, PLACE)
        connect()
        val home = template() as MapWithContentTemplate
        assertEquals(3, home.mapController!!.mapActionStrip!!.actions.size)
        assertEquals(1, home.actionStrip!!.actions.size)
        val saved = rows(home).first()
        assertEquals(listOf(text(R.string.spot_home), PLACE.name), listOf(saved.title.toString(), saved.texts.first().toString()))

        click(saved)
        val routes = template() as MapWithContentTemplate
        assertEquals(3, rows(routes).size)
        assertEquals(Kind.SCENIC, carPreview.value.first().kind)
        val surface = car.getCarService(androidx.car.app.testing.TestAppManager::class.java).surfaceCallback as CarMapSurface
        surface.onSurfaceAvailable(SurfaceContainer(Surface(SurfaceTexture(0)), 800, 480, 160))
        idle()
        assertEquals(3, panes.last().preview.size)
    }

    @Test fun `search offers saved places, their words and web hits`() {
        val web = Hit("Carrer del Web 1", "Dénia", "address", listOf(38.84, 0.11))
        trips.web = listOf(OnlineHit(web, Source.PHOTON))
        app.store.setSpot(Spot.HOME, PLACE)
        connect()
        fun names() = (template() as SearchTemplate).itemList!!.items.map { (it as Row).title.toString() }
        screens.push(CarSearchScreen(car, trips))
        assertEquals(listOf(PLACE.name), names())
        screens.push(CarSearchScreen(car, trips, "home"))
        idle()
        assertEquals(listOf(PLACE.name, web.name), names())
    }

    @Test fun `favourites are kept, renamed, shown and found by name`() {
        val other = listOf(38.83, 0.12)
        app.store.setFavourite(PLACE.at, PLACE.copy(name = "Grandma"))
        app.store.setFavourite(other, PLACE.copy(name = "Tennis", at = other))
        app.store.setFavourite(PLACE.at, PLACE.copy(name = "Oma"))
        // Read from the file, as after a restart.
        assertEquals(listOf("Oma", "Tennis"), io.github.norobb.longcut.data.Store(app).favourites().map { it.name })
        connect()
        screens.push(CarSearchScreen(car, trips, "enni"))
        idle()
        assertEquals("Tennis", ((template() as SearchTemplate).itemList!!.items.first() as Row).title.toString())
        app.store.setFavourite(other, null)
        assertEquals(listOf("Oma"), app.store.favourites().map { it.name })
    }

    @Test fun `in the car guidance is by car`() {
        connect()
        screens.push(CarRouteScreen(car, trips, PLACE))
        idle()
        click(rows(template()).first())
        assertEquals(Profile.CAR, Guide.state.value!!.session.profile)
    }

    @Test fun `a target while guiding lies on top of the guidance`() {
        Guide.state.value = GuideState(io.github.norobb.longcut.data.Session(route(Kind.SCENIC, 18), Profile.CAR, PLACE, null, 1))
        connect(Intent(androidx.car.app.CarContext.ACTION_NAVIGATE, Uri.parse("geo:38.8436,0.1108")))
        assertTrue(top is CarRouteScreen)
        session.onNewIntent(Intent(androidx.car.app.CarContext.ACTION_NAVIGATE, Uri.parse("geo:0,0?q=Castell")))
        assertTrue(top is CarSearchScreen)
        screens.pop()
        assertTrue(top is CarGuideScreen)
    }

    @Test fun `while a new route is computed the trip is loading`() {
        connect()
        val view = NavView(HERE, 0.0, step = 0, stepDistM = 40.0, leftM = 1500.0, leftS = 600.0)
        val s = GuideState(io.github.norobb.longcut.data.Session(route(Kind.DIRECT, 10), Profile.CAR, PLACE, null, 1), view = view)
        assertEquals(1, trip(car, s)!!.steps.size)
        val loading = trip(car, s.copy(rerouting = true))!!
        assertTrue(loading.isLoading)
        assertTrue(loading.steps.isEmpty())
    }

    @Test fun `the test drive stores nothing and ends with the car`() {
        connect()
        car.getCarService(TestNavigationManager::class.java).navigationManagerCallback!!.onAutoDriveEnabled()
        assertTrue(Guide.simulating)
        screens.push(CarRouteScreen(car, trips, PLACE))
        idle()
        click(rows(template()).first())
        assertNotNull(Guide.state.value)
        assertNull(app.store.session())
        controller.moveToState(Lifecycle.State.DESTROYED)
        assertNull(Guide.state.value)
        assertTrue(!Guide.simulating)
    }

    @Test fun `the cluster gets the map and no navigation`() {
        val cluster = LongcutClusterSession { Pane(it).also(panes::add) }
        car.lifecycleOwner.registry.currentState = Lifecycle.State.RESUMED
        controller = SessionController(cluster, car, Intent()).moveToState(Lifecycle.State.RESUMED)
        assertNotNull((template() as NavigationTemplate).actionStrip)
        val surface = car.getCarService(androidx.car.app.testing.TestAppManager::class.java).surfaceCallback as CarMapSurface
        surface.onSurfaceAvailable(SurfaceContainer(Surface(SurfaceTexture(0)), 400, 240, 160))
        carPreview.value = listOf(route(Kind.DIRECT, 10))
        idle()
        assertTrue(panes.single().preview.isEmpty())
        controller.moveToState(Lifecycle.State.DESTROYED)
        assertTrue(panes.single().closed)
        assertEquals(0, car.getCarService(TestNavigationManager::class.java).navigationStartedCount)
    }

    @Test fun `guidance posts a turn-by-turn notification for the car`() {
        val view = NavView(HERE, 0.0, step = 0, stepDistM = 40.0, leftM = 1500.0, leftS = 600.0)
        val way = route(Kind.DIRECT, 10)
        Guide.state.value = GuideState(io.github.norobb.longcut.data.Session(way, Profile.CAR, PLACE, null, 1), view = view)
        val service = org.robolectric.Robolectric.buildService(GuideService::class.java).create().startCommand(0, 0).get()
        val n = shadowOf(service).lastForegroundNotification
        assertTrue(CarAppExtender.isExtended(n))
        assertEquals(Notification.CATEGORY_NAVIGATION, n.category)
        assertTrue(n.flags and Notification.FLAG_ONGOING_EVENT != 0)
        val shown = CarAppExtender(n)
        assertEquals(app.resources.distance(40.0), shown.contentTitle.toString())
        assertEquals(app.resources.instruction(way.steps[0]), shown.contentText.toString())
        assertNotNull(shown.contentIntent)
    }
}
