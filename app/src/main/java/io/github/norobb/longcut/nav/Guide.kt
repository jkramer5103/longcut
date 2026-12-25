package io.github.norobb.longcut.nav

import android.content.Context
import android.content.Intent
import io.github.norobb.longcut.App
import io.github.norobb.longcut.core.Fix
import io.github.norobb.longcut.core.NavView
import io.github.norobb.longcut.data.Session
import io.github.norobb.longcut.data.Walk
import io.github.norobb.longcut.data.canLocate
import kotlinx.coroutines.flow.MutableStateFlow

/** Was die laufende Führung zeigt. `view` ist null, bis der erste Standort da ist. */
data class GuideState(
    val session: Session,
    val view: NavView? = null,
    val voice: Boolean = true,
    /** Neue Route wird gerade gerechnet. */
    val rerouting: Boolean = false,
    val weakGps: Boolean = false,
    /** Letzter Standort, ungeglättet: neben der Route zählt er, nicht der Punkt auf der Linie. */
    val fix: Fix? = null,
    /** Blickrichtung für Kamera und Rückweg-Pfeil in Grad. */
    val heading: Double = 0.0,
)

/** Brücke zwischen Führungsdienst und Oberfläche: der Dienst schreibt, die Oberfläche liest. */
object Guide {
    val state = MutableStateFlow<GuideState?>(null)
    /** Gerade beendeter Weg, bis Ankunft und Rückmeldung geschlossen sind. Schon im [io.github.norobb.longcut.data.Store] gesichert. */
    val finished = MutableStateFlow<Walk?>(null)
    /** Kamera führt mit. Die Karte setzt false, sobald sie von Hand bewegt wird. */
    val following = MutableStateFlow(true)

    /** Nur aus dem Vordergrund aufrufen, sonst verweigert Android den Standortdienst. */
    fun start(ctx: Context, session: Session) {
        if (!canLocate(ctx)) return
        val store = (ctx.applicationContext as App).store
        finished.value = null
        following.value = true
        state.value = GuideState(session, voice = store.settings().voice)
        store.save(session)
        // Scheitert der Start, bleibt die Session liegen und `resume` versucht es beim nächsten Öffnen.
        runCatching { ctx.startForegroundService(Intent(ctx, GuideService::class.java)) }.onFailure { state.value = null }
    }

    /** Beim Öffnen der App: eine unterbrochene Führung fortsetzen oder eine veraltete abschließen. */
    fun resume(ctx: Context) {
        if (state.value != null) return
        val session = (ctx.applicationContext as App).store.session() ?: return
        if (!expired(session, System.currentTimeMillis())) return start(ctx, session)
        record(ctx, session, session.state?.walkedM ?: 0.0, arrived = false, end = lastActive(session))
    }

    fun stop(ctx: Context) = end(ctx, arrived = false)

    fun voice(on: Boolean) { state.value = state.value?.copy(voice = on) }

    internal fun end(ctx: Context, arrived: Boolean) {
        val s = state.value ?: return
        record(ctx, s.session, s.session.state?.walkedM ?: 0.0, arrived, System.currentTimeMillis())?.let { finished.value = it }
        state.value = null
        ctx.stopService(Intent(ctx, GuideService::class.java))
    }

    private fun record(ctx: Context, s: Session, walkedM: Double, arrived: Boolean, end: Long): Walk? {
        val store = (ctx.applicationContext as App).store
        val walk = if (walkedM > 100) Walk(s.started, end, s.profile, s.to?.name.orEmpty(), s.route, walkedM, arrived).also(store::save) else null
        store.save(null as Session?)
        return walk
    }
}
