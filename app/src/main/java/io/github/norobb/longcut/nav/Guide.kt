package io.github.norobb.longcut.nav

import android.content.Context
import android.content.Intent
import io.github.norobb.longcut.App
import io.github.norobb.longcut.core.Camera
import io.github.norobb.longcut.core.Fix
import io.github.norobb.longcut.core.NavView
import io.github.norobb.longcut.data.Session
import io.github.norobb.longcut.data.Walk
import io.github.norobb.longcut.data.canLocate
import io.github.norobb.longcut.live.CameraAlert
import io.github.norobb.longcut.live.LiveEvent
import io.github.norobb.longcut.map.meters
import kotlinx.coroutines.flow.MutableStateFlow

/** Was die laufende Führung zeigt. `view` ist null, bis der erste Standort da ist. */
data class GuideState(
    val session: Session,
    val view: NavView? = null,
    val voice: Boolean = true,
    /** Neue Route wird gerade gerechnet. */
    val rerouting: Boolean = false,
    val weakGps: Boolean = false,
    /** No GPS, but the core goes on with the last speed (car, tunnel): turns still count. */
    val coasting: Boolean = false,
    /** Letzter Standort, ungeglättet: neben der Route zählt er, nicht der Punkt auf der Linie. */
    val fix: Fix? = null,
    /** Blickrichtung für Kamera und Rückweg-Pfeil in Grad. */
    val heading: Double = 0.0,
    /** Nur im Auto und mit eingeschalteten Live-Daten. */
    val traffic: List<LiveEvent> = emptyList(),
    /** Blitzer entlang der Route; leer, wo die Warnung aus ist. */
    val cameras: List<Camera> = emptyList(),
    val alert: CameraAlert? = null,
    val offer: Offer? = null,
) {
    /** A shared route that has not been reached yet: guidance only shows the way to its start. */
    val approaching get() = session.shared && session.done == null && view != null && view.state.saidStage == 0 && !view.state.arrived
    /** Straight-line metres from the last position to the start of the route. */
    val toStart get() = fix?.let { meters(it.at, session.route.line.first()) } ?: 0.0
    /** Not on the route: the position is the measured one, not a point on the line. */
    val aside get() = approaching || view?.offRoute == true
}

/** Vorschlag für einen anderen Weg; gefahren wird er nur auf Zustimmung. */
data class Offer(val savedS: Int, val closed: Boolean)

/** Brücke zwischen Führungsdienst und Oberfläche: der Dienst schreibt, die Oberfläche liest. */
object Guide {
    val state = MutableStateFlow<GuideState?>(null)
    /** Gerade beendeter Weg, bis Ankunft und Rückmeldung geschlossen sind. Schon im [io.github.norobb.longcut.data.Store] gesichert. */
    val finished = MutableStateFlow<Walk?>(null)
    /** Kamera führt mit. Die Karte setzt false, sobald sie von Hand bewegt wird. */
    val following = MutableStateFlow(true)
    /** The car's test drive: positions come from the route, nothing is stored. */
    @Volatile var simulating = false

    /** Nur aus dem Vordergrund aufrufen, sonst verweigert Android den Standortdienst. */
    fun start(ctx: Context, session: Session) {
        if (!canLocate(ctx)) return
        val store = (ctx.applicationContext as App).store
        finished.value = null
        following.value = true
        state.value = GuideState(session, voice = store.settings().voice)
        if (!simulating) store.save(session)
        // Scheitert der Start, bleibt die Session liegen und `resume` versucht es beim nächsten Öffnen.
        runCatching { ctx.startForegroundService(Intent(ctx, GuideService::class.java)) }.onFailure { state.value = null }
    }

    /** Beim Öffnen der App: eine unterbrochene Führung fortsetzen oder eine veraltete abschließen. */
    fun resume(ctx: Context) {
        if (state.value != null) return
        val session = (ctx.applicationContext as App).store.session() ?: return
        // Angekommen, aber noch da: der Rückblick ließ sich beim letzten Mal nicht speichern.
        val arrived = session.state?.arrived == true
        if (!arrived && !expired(session, System.currentTimeMillis())) return start(ctx, session)
        record(ctx, session, arrived, end = lastActive(session))
    }

    fun stop(ctx: Context) = end(ctx, arrived = false)

    /** Antwort auf [GuideState.offer]. */
    fun answer(ctx: Context, take: Boolean) {
        ctx.startService(Intent(ctx, GuideService::class.java).setAction(if (take) GuideService.TAKE else GuideService.KEEP))
    }

    fun voice(on: Boolean) { state.value = state.value?.copy(voice = on) }

    internal fun end(ctx: Context, arrived: Boolean) {
        val s = state.value ?: return
        record(ctx, s.session, arrived, System.currentTimeMillis())?.let { finished.value = it }
        state.value = null
        ctx.stopService(Intent(ctx, GuideService::class.java))
    }

    private fun record(ctx: Context, s: Session, arrived: Boolean, end: Long): Walk? {
        if (simulating) return null
        val store = (ctx.applicationContext as App).store
        val walk = if (s.walkedM > 100) Walk(s.started, end, s.profile, s.to?.name.orEmpty(), joined(s.done, s.route), s.walkedM, arrived, passedM = passed(s), shared = s.shared) else null
        // Die Session geht erst, wenn der Rückblick auf der Platte liegt.
        if (walk == null || store.save(walk)) store.save(null as Session?)
        return walk
    }
}
