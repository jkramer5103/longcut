package app.umweg.ui

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.umweg.App
import app.umweg.R
import app.umweg.core.CoreError
import app.umweg.core.Err
import app.umweg.core.Fix
import app.umweg.core.Hit
import app.umweg.core.LatLon
import app.umweg.core.Meta
import app.umweg.core.RoundReq
import app.umweg.core.Route
import app.umweg.core.RouteReq
import app.umweg.data.Session
import app.umweg.data.Settings
import app.umweg.data.fixes
import app.umweg.data.mapFiles
import app.umweg.map.MapFiles
import app.umweg.nav.Guide
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** Seiten über der Karte. [Home] ist die Karte selbst. */
sealed interface Page {
    data object Home : Page
    /** `start` = es wird der Startpunkt gesucht, sonst das Ziel. */
    data class Search(val start: Boolean = false) : Page
    data object Walks : Page
    data class WalkDetail(val id: Long) : Page
    data object Regions : Page
    data object Settings : Page
    data object Sources : Page
}

enum class PlanStatus { LOCATING, LOADING, READY, FAILED }

/** Eine Planung: Weg zu einem Ziel oder, mit `roundMin`, ein Rundweg. */
data class Plan(
    val to: Hit? = null,
    /** Null = aktueller Standort. */
    val from: Hit? = null,
    val roundMin: Int? = null,
    /** Gewünschte Ankunft in Unix-Sekunden. */
    val arriveBy: Long? = null,
    val status: PlanStatus = PlanStatus.LOCATING,
    val routes: List<Route> = emptyList(),
    val picked: Int = 0,
    /** Bei FAILED; null = kein Standort. */
    val err: Err? = null,
    /** Diese Berechnung läuft oder lief auf dem eigenen Server. */
    val server: Boolean = false,
    /** Rundweg: andere Zahl, andere Vorschläge. */
    val seed: Int = 0,
) {
    val route get() = routes.getOrNull(picked)
}

class AppModel(app: Application) : AndroidViewModel(app) {
    private val umweg = app as App
    val store = umweg.store
    val core = umweg.core

    val pages = mutableStateListOf<Page>(Page.Home)
    fun open(p: Page) { if (pages.last() != p) pages += p }
    fun back() { if (pages.size > 1) pages.removeAt(pages.lastIndex) }
    /** Suchtext aus einem Link; die Suchseite übernimmt ihn und setzt ihn auf null. */
    var searchText by mutableStateOf<String?>(null)

    var settings by mutableStateOf(store.settings())
        private set
    fun update(f: (Settings) -> Settings) {
        settings = f(settings)
        store.save(settings)
    }

    /** Null, bis die Regionen gelesen sind. */
    var regions by mutableStateOf<List<Meta>?>(null)
        private set
    var maps by mutableStateOf<List<MapFiles>>(emptyList())
        private set
    fun reloadRegions() = viewModelScope.launch {
        val r = try { core.reload() } catch (_: CoreError) { emptyList() }
        maps = mapFiles(getApplication(), r)
        regions = r
    }

    var here by mutableStateOf<Fix?>(null)
        private set
    private var locating: Job? = null
    /** Nur solange die App sichtbar ist; während der Führung liefert der Dienst. */
    fun locate(on: Boolean) {
        locating?.cancel()
        locating = if (on) viewModelScope.launch { fixes(getApplication(), 2_000).collect { here = it } } else null
    }

    var plan by mutableStateOf<Plan?>(null)
        private set
    private var planning: Job? = null

    fun goTo(hit: Hit) {
        store.remember(hit)
        pages.retainAll { it == Page.Home }
        compute(Plan(to = hit))
    }
    /** Ziel per langem Druck: Name aus der Umgebung, sonst nur der Punkt. */
    fun goTo(at: LatLon) {
        viewModelScope.launch {
            val near = try { core.reverse(at) } catch (_: CoreError) { null }
            goTo((near ?: Hit(getApplication<App>().getString(R.string.map_point), kind = "point", at = at)).copy(at = at))
        }
    }
    fun roundTrip(min: Int) = compute(Plan(roundMin = min))
    fun otherRounds() { plan?.let { compute(it.copy(seed = it.seed + 1)) } }
    fun startFrom(hit: Hit?) { plan?.let { pages.retainAll { p -> p == Page.Home }; compute(it.copy(from = hit)) } }
    fun arriveBy(unix: Long?) { plan?.let { compute(it.copy(arriveBy = unix)) } }
    fun retry(server: Boolean = false) { plan?.let { compute(it.copy(server = server)) } }
    fun pick(i: Int) { plan = plan?.copy(picked = i) }
    fun closePlan() { planning?.cancel(); plan = null }

    private fun compute(p: Plan) {
        planning?.cancel()
        plan = p.copy(status = PlanStatus.LOCATING, routes = emptyList(), picked = 0, err = null)
        planning = viewModelScope.launch {
            try {
                val from = p.from?.at ?: position() ?: run { plan = p.copy(status = PlanStatus.FAILED, err = null); return@launch }
                plan = plan?.copy(status = PlanStatus.LOADING)
                val now = System.currentTimeMillis() / 1000
                val s = settings
                val r = if (p.roundMin != null) core.round(RoundReq(from, s.profile, s.taste, now, p.roundMin * 60.0, p.seed))
                else core.route(RouteReq(from, p.to!!.at, s.profile, s.taste, now, p.arriveBy?.let { (it - now).toDouble().coerceAtLeast(0.0) }), p.server)
                plan = if (r.routes.isEmpty()) p.copy(status = PlanStatus.FAILED, err = Err.NO_ROUTE) else p.copy(status = PlanStatus.READY, routes = r.routes, picked = 0, err = null)
            } catch (e: CoreError) {
                plan = p.copy(status = PlanStatus.FAILED, err = e.err)
            }
        }
    }

    private suspend fun position(): LatLon? =
        here?.takeIf { System.currentTimeMillis() - it.t < 120_000 }?.at
            ?: withTimeoutOrNull(12_000) { fixes(getApplication(), 1_000).first() }?.also { here = it }?.at

    fun start() {
        val p = plan ?: return
        val r = p.route ?: return
        Guide.start(getApplication(), Session(r, settings.profile, p.to, null, System.currentTimeMillis()))
        closePlan()
    }

    init { reloadRegions() }
}
