package app.umweg.nav

import android.content.Context
import app.umweg.core.NavView
import app.umweg.data.Session
import app.umweg.data.Walk
import kotlinx.coroutines.flow.MutableStateFlow

/** Was die laufende Führung zeigt. `view` ist null, bis der erste Standort da ist. */
data class GuideState(
    val session: Session,
    val view: NavView? = null,
    val voice: Boolean = true,
    /** Neue Route wird gerade gerechnet. */
    val rerouting: Boolean = false,
    val weakGps: Boolean = false,
)

/** Brücke zwischen Führungsdienst und Oberfläche: der Dienst schreibt, die Oberfläche liest. */
object Guide {
    val state = MutableStateFlow<GuideState?>(null)
    /** Gerade beendeter Weg, bis Ankunft und Rückmeldung geschlossen sind. Schon im [app.umweg.data.Store] gesichert. */
    val finished = MutableStateFlow<Walk?>(null)

    fun start(ctx: Context, session: Session) { state.value = GuideState(session) }
    fun stop(ctx: Context) { state.value = null }
    fun voice(on: Boolean) { state.value = state.value?.copy(voice = on) }
}
