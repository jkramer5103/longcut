package io.github.norobb.longcut.car

import android.Manifest
import androidx.activity.OnBackPressedCallback
import androidx.annotation.StringRes
import androidx.car.app.CarContext
import androidx.car.app.CarToast
import androidx.car.app.Screen
import androidx.car.app.ScreenManager
import androidx.car.app.constraints.ConstraintManager
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.CarIcon
import androidx.car.app.model.ItemList
import androidx.car.app.model.ListTemplate
import androidx.car.app.model.MessageTemplate
import androidx.car.app.model.ParkedOnlyOnClickListener
import androidx.car.app.model.Row
import androidx.car.app.model.SearchTemplate
import androidx.car.app.model.SectionedItemList
import androidx.car.app.model.Template
import androidx.core.graphics.drawable.IconCompat
import androidx.lifecycle.lifecycleScope
import io.github.norobb.longcut.App
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.Kind
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.data.Session
import io.github.norobb.longcut.data.canLocate
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.ui.label
import io.github.norobb.longcut.ui.minutes
import io.github.norobb.longcut.ui.text
import io.github.norobb.longcut.widget.ROUND_MINUTES
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val CarContext.app get() = applicationContext as App

private fun CarContext.icon(res: Int) = CarIcon.Builder(IconCompat.createWithResource(this, res)).build()

private fun row(title: String, onClick: () -> Unit) = Row.Builder().setTitle(title).setOnClickListener(onClick)

/** Start: letzte Ziele, Rundwege, Suche in der Leiste. */
class CarHomeScreen(ctx: CarContext, private val trips: CarTrips) : Screen(ctx) {
    override fun onGetTemplate(): Template {
        if (!canLocate(carContext)) return permission()
        val list = ListTemplate.Builder().setTitle(carContext.getString(R.string.app_name)).setHeaderAction(Action.APP_ICON)
            .setActionStrip(
                ActionStrip.Builder().addAction(
                    Action.Builder().setIcon(carContext.icon(R.drawable.ic_search))
                        .setOnClickListener { screenManager.push(CarSearchScreen(carContext, trips)) }.build(),
                ).build(),
            )
        // Das Auto zeigt nur wenige Zeilen; die Rundwege bleiben immer drin.
        val limit = if (carContext.carAppApiLevel >= 2) {
            carContext.getCarService(ConstraintManager::class.java).getContentLimit(ConstraintManager.CONTENT_LIMIT_TYPE_LIST)
        } else 6
        val recents = carContext.app.store.recents().take((limit - ROUND_MINUTES.size).coerceAtLeast(0))
        if (recents.isNotEmpty()) list.section(R.string.search_recents, recents.map { place(it) })
        list.section(
            R.string.home_round,
            ROUND_MINUTES.map { min ->
                row(carContext.getString(R.string.home_minutes, min)) { screenManager.push(CarRouteScreen(carContext, trips, null, min)) }.build()
            },
        )
        return list.build()
    }

    private fun ListTemplate.Builder.section(@StringRes header: Int, rows: List<Row>) {
        val items = ItemList.Builder().apply { rows.forEach(::addItem) }.build()
        addSectionedList(SectionedItemList.create(items, carContext.getString(header)))
    }

    private fun place(hit: Hit) = row(hit.name) { screenManager.push(CarRouteScreen(carContext, trips, hit)) }
        .apply { if (hit.area.isNotBlank()) addText(hit.area) }.build()

    private fun permission(): Template = MessageTemplate.Builder(carContext.getString(R.string.home_ask))
        .setHeaderAction(Action.APP_ICON)
        .addAction(
            Action.Builder().setTitle(carContext.getString(R.string.home_allow)).setOnClickListener(
                // Der Dialog erscheint auf dem Handy, deshalb nur im Stand.
                ParkedOnlyOnClickListener.create { carContext.requestPermissions(listOf(Manifest.permission.ACCESS_FINE_LOCATION)) { _, _ -> invalidate() } },
            ).build(),
        ).build()
}

class CarSearchScreen(ctx: CarContext, private val trips: CarTrips, private var query: String = "") : Screen(ctx) {
    private var hits = emptyList<Hit>()
    private var message = R.string.search_none
    private var searching: Job? = null

    init { if (query.isNotBlank()) search(query) }

    private fun search(text: String) {
        query = text
        searching?.cancel()
        searching = if (text.isBlank()) null else lifecycleScope.launch {
            delay(250)
            hits = try {
                message = R.string.search_none
                trips.search(text, null)
            } catch (e: CoreError) {
                message = e.err.text
                emptyList()
            }
            searching = null
            invalidate()
        }
        if (text.isBlank()) hits = emptyList()
        invalidate()
    }

    override fun onGetTemplate(): Template {
        val b = SearchTemplate.Builder(object : SearchTemplate.SearchCallback {
            override fun onSearchTextChanged(searchText: String) { if (searchText != query) search(searchText) }
            override fun onSearchSubmitted(searchText: String) { if (searchText != query) search(searchText) }
        }).setHeaderAction(Action.BACK).setSearchHint(carContext.getString(R.string.search_hint)).setInitialSearchText(query)
        if (searching != null) return b.setLoading(true).build()
        val list = ItemList.Builder()
        if (query.isNotBlank()) list.setNoItemsMessage(carContext.getString(message))
        hits.forEach { hit ->
            list.addItem(
                row(hit.name) {
                    carContext.app.store.remember(hit)
                    screenManager.push(CarRouteScreen(carContext, trips, hit))
                }.apply { if (hit.area.isNotBlank()) addText(hit.area) }.build(),
            )
        }
        return b.setItemList(list.build()).build()
    }
}

/** Routenwahl zu [to], ohne Ziel Rundwege von [roundMin] Minuten. */
class CarRouteScreen(ctx: CarContext, private val trips: CarTrips, private val to: Hit?, private val roundMin: Int? = null) : Screen(ctx) {
    private var routes: List<Route>? = null
    private var failed: Int? = null

    init { load() }

    private fun load() {
        routes = null
        failed = null
        lifecycleScope.launch {
            try {
                val from = trips.here()
                if (from == null) failed = R.string.route_no_location
                else routes = trips.routes(from, to, roundMin).sortedBy { it.kind }
                    .also { if (it.isEmpty()) failed = if (to == null) R.string.route_err_round else R.string.err_no_route }
            } catch (e: CoreError) {
                failed = e.err.text
            }
            invalidate()
        }
    }

    private val title get() = to?.name ?: carContext.getString(R.string.route_round_title)

    override fun onGetTemplate(): Template {
        failed?.let {
            return MessageTemplate.Builder(carContext.getString(it)).setTitle(title).setHeaderAction(Action.BACK)
                .addAction(Action.Builder().setTitle(carContext.getString(R.string.retry)).setOnClickListener { load(); invalidate() }.build())
                .build()
        }
        val b = ListTemplate.Builder().setTitle(title).setHeaderAction(Action.BACK)
        val found = routes ?: return b.setLoading(true).build()
        val base = (found.firstOrNull { it.kind == Kind.DIRECT } ?: found.minBy { it.durS }).durS
        val res = carContext.resources
        val list = ItemList.Builder()
        found.forEach { route ->
            val item = row(res.getString(route.kind.label)) { start(route) }
                .addText("${res.minutes(route.durS)}, ${res.distance(route.lenM)}")
            // Mehrzeit gegenüber dem direkten Weg.
            if (to != null && route.kind != Kind.DIRECT) {
                val extra = Math.round((route.durS - base) / 60)
                item.addText(if (extra <= 0) res.getString(R.string.route_same) else res.getString(R.string.route_extra, res.minutes(extra * 60.0)))
            }
            list.addItem(item.build())
        }
        return b.setSingleList(list.build()).build()
    }

    private fun start(route: Route) {
        // Eine laufende Führung erst abschließen, damit sie im Rückblick bleibt.
        if (Guide.state.value != null) Guide.stop(carContext)
        Guide.start(carContext, Session(route, carContext.app.store.settings().profile, to, null, System.currentTimeMillis()))
        // Ohne Standortrecht oder wenn Android den Dienst verweigert, bleibt die Führung aus.
        if (Guide.state.value == null) return CarToast.makeText(carContext, R.string.route_no_location, CarToast.LENGTH_LONG).show()
        val screens = carContext.getCarService(ScreenManager::class.java)
        screens.popToRoot()
        screens.push(CarGuideScreen(carContext))
    }
}

class CarGuideScreen(ctx: CarContext) : Screen(ctx) {
    init {
        // Zurück führt nicht aus einer laufenden Führung; dafür gibt es „Beenden“.
        ctx.onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = Unit
        })
    }

    override fun onGetTemplate(): Template = guideTemplate(carContext, Guide.state.value)
}
