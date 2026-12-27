package io.github.norobb.longcut.car

import android.content.Context
import io.github.norobb.longcut.App
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.CoreError
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.RoundReq
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.RouteReq
import io.github.norobb.longcut.core.SearchReq
import io.github.norobb.longcut.data.OnlineHit
import io.github.norobb.longcut.data.fixes
import io.github.norobb.longcut.data.needsOnline
import io.github.norobb.longcut.ui.place.named
import io.github.norobb.longcut.ui.search.askOnline
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull

/** Was die Auto-Bildschirme vor der Führung brauchen: Standort, Suche, Planung. Wirft [io.github.norobb.longcut.core.CoreError]. */
interface CarTrips {
    suspend fun here(): LatLon?
    suspend fun search(text: String, near: LatLon?): List<Hit>
    /** Ohne [to] ein Rundweg von [roundMin] Minuten. */
    suspend fun routes(from: LatLon, to: Hit?, roundMin: Int?): List<Route>
    /** Web hits where the own maps lack something; empty if switched off or unreachable. */
    suspend fun online(text: String, local: List<Hit>): List<OnlineHit> = emptyList()
    suspend fun hasRegion(): Boolean = true
}

class AppTrips(private val ctx: Context) : CarTrips {
    private val app = ctx.applicationContext as App

    override suspend fun here() = withTimeoutOrNull(12_000) { fixes(ctx, 1_000).first() }?.at

    /** The last known position; search must not wait for a fresh one. */
    private suspend fun last() = withTimeoutOrNull(500) { fixes(ctx, 1_000).first() }?.at

    override suspend fun search(text: String, near: LatLon?) = app.core.search(SearchReq(text, near ?: last(), limit = 6)).map { it.named(ctx.resources) }

    override suspend fun online(text: String, local: List<Hit>): List<OnlineHit> {
        if (!app.store.settings().onlineSearch || text.trim().length < 3 || !needsOnline(text, local)) return emptyList()
        // As on the phone: the text only leaves once typing rests.
        delay(180)
        return askOnline(text, last(), ctx.resources.configuration.locales[0].language, local).hits
    }

    override suspend fun hasRegion() = app.store.settings().onlineMap || try { app.core.regions().isNotEmpty() } catch (_: CoreError) { true }

    override suspend fun routes(from: LatLon, to: Hit?, roundMin: Int?): List<Route> {
        val s = app.store.settings()
        val now = System.currentTimeMillis() / 1000
        return if (to == null) app.core.round(RoundReq(from, Profile.CAR, s.taste, now, roundMin!! * 60.0, avoid = s.avoiding(Profile.CAR)), s.onlineMap).routes
        else app.core.route(RouteReq(from, to.at, Profile.CAR, s.taste, now, avoid = s.avoiding(Profile.CAR)), s.onlineMap, to.countryCode.orEmpty()).routes
    }
}

internal fun point(ctx: Context, name: String?, at: LatLon) = Hit(name ?: ctx.getString(R.string.map_point), kind = "point", at = at)
