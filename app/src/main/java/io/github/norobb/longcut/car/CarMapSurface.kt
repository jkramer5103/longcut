package io.github.norobb.longcut.car

import android.app.Presentation
import android.content.Context
import android.graphics.Rect
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.view.Surface
import android.view.View
import androidx.car.app.SurfaceCallback
import androidx.car.app.SurfaceContainer
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.nav.GuideState
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/** Inhalt der Kartenfläche. Getrennt, damit Aufbau und Abbau ohne MapLibre prüfbar sind. */
interface MapPane {
    val view: View
    /** [area] ist der von der Bedienung des Autos freie Ausschnitt. */
    fun show(state: GuideState?, area: Rect)
    fun style(dark: Boolean)
    /** Von Hand verschoben, Strecke wie bei `GestureDetector.onScroll`. */
    fun scroll(dx: Float, dy: Float)
    fun zoom(factor: Float)
    fun close()
}

/** Zeichnet in die Fläche des Autos: virtuelles Display mit Presentation darauf. */
class CarMapSurface(private val car: Context, private val pane: (Context) -> MapPane, private val dark: () -> Boolean) : SurfaceCallback {
    private var display: VirtualDisplay? = null
    private var window: Presentation? = null
    internal var shown: MapPane? = null
        private set
    private var surface: Surface? = null
    private var area = Rect()
    private var following: Job? = null
    private val scope = MainScope()

    override fun onSurfaceAvailable(surfaceContainer: SurfaceContainer) {
        show(surfaceContainer.surface ?: return, surfaceContainer.width, surfaceContainer.height, surfaceContainer.dpi)
    }

    /** Neue Größe heißt neues Display: alles Alte weg, dann neu. */
    fun show(target: Surface, width: Int, height: Int, dpi: Int) {
        detach()
        if (!target.isValid || width <= 0 || height <= 0) return
        val next = car.getSystemService(DisplayManager::class.java)
            .createVirtualDisplay("longcut-map", width, height, dpi, target, DisplayManager.VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY) ?: return
        surface = target
        display = next
        area = Rect(0, 0, width, height)
        val p = Presentation(car, next.display)
        val content = pane(p.context)
        p.setContentView(content.view)
        p.show()
        window = p
        shown = content
        content.style(dark())
        following = scope.launch { Guide.state.collect { content.show(it, area) } }
    }

    override fun onVisibleAreaChanged(visibleArea: Rect) {
        area = Rect(visibleArea)
        shown?.show(Guide.state.value, area)
    }

    override fun onScroll(distanceX: Float, distanceY: Float) { shown?.scroll(distanceX, distanceY) }

    override fun onScale(focusX: Float, focusY: Float, scaleFactor: Float) { shown?.zoom(scaleFactor) }

    override fun onSurfaceDestroyed(surfaceContainer: SurfaceContainer) {
        // Ein verspätetes Abmelden der alten Fläche darf die neue nicht treffen.
        if (surfaceContainer.surface === surface) detach()
    }

    fun restyle() { shown?.style(dark()) }

    fun detach() {
        following?.cancel()
        following = null
        shown?.close()
        shown = null
        window?.dismiss()
        window = null
        display?.release()
        display = null
        surface = null
    }

    fun close() {
        detach()
        scope.cancel()
    }
}
