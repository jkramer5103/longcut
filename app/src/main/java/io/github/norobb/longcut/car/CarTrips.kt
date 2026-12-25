package io.github.norobb.longcut.car

import android.content.Context
import io.github.norobb.longcut.App
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.core.LatLon
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.RoundReq
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.core.RouteReq
import io.github.norobb.longcut.core.SearchReq
import io.github.norobb.longcut.data.fixes
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull

/** Was die Auto-Bildschirme vor der Führung brauchen: Standort, Suche, Planung. Wirft [io.github.norobb.longcut.core.CoreError]. */
interface CarTrips {
    suspend fun here(): LatLon?
    suspend fun search(text: String, near: LatLon?): List<Hit>
    /** Ohne [to] ein Rundweg von [roundMin] Minuten. */
    suspend fun routes(from: LatLon, to: Hit?, roundMin: Int?): List<Route>
}

class AppTrips(private val ctx: Context) : CarTrips {
    private val app = ctx.applicationContext as App

    override suspend fun here() = withTimeoutOrNull(12_000) { fixes(ctx, 1_000).first() }?.at

    override suspend fun search(text: String, near: LatLon?) = app.core.search(SearchReq(text, near, limit = 6))

    override suspend fun routes(from: LatLon, to: Hit?, roundMin: Int?): List<Route> {
        val s = app.store.settings()
        val now = System.currentTimeMillis() / 1000
        return if (to == null) app.core.round(RoundReq(from, Profile.CAR, s.taste, now, roundMin!! * 60.0)).routes
        else app.core.route(RouteReq(from, to.at, Profile.CAR, s.taste, now)).routes
    }
}

internal fun point(ctx: Context, name: String?, at: LatLon) = Hit(name ?: ctx.getString(R.string.map_point), kind = "point", at = at)
