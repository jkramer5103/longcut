package io.github.norobb.longcut

import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.car.app.CarContext
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import io.github.norobb.longcut.core.Hit
import io.github.norobb.longcut.data.Appearance
import io.github.norobb.longcut.data.linkCode
import io.github.norobb.longcut.geo.parseGeo
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.Page
import io.github.norobb.longcut.ui.Root
import io.github.norobb.longcut.ui.LongcutTheme
import io.github.norobb.longcut.widget.ACTION_ROUND
import io.github.norobb.longcut.widget.EXTRA_MINUTES
import io.github.norobb.longcut.widget.ROUND_MINUTES

private const val PENDING = "pending"

/** Ein Auftrag von außen (Link, Widget), der wartet, bis die App so weit ist. Übersteht eine Drehung. */
class LaunchModel : ViewModel() {
    var pending by mutableStateOf<Intent?>(null)
}

class MainActivity : ComponentActivity() {
    private val model by viewModels<AppModel>()
    private val launch by viewModels<LaunchModel>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // Nach Drehung oder aus den letzten Apps kommt derselbe Intent erneut; dann nichts wiederholen.
        if (savedInstanceState == null && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) launch.pending = intent
        // A link that still waits for the welcome steps must survive the process being ended in the meantime.
        @Suppress("DEPRECATION")
        if (savedInstanceState != null && launch.pending == null) launch.pending = savedInstanceState.getParcelable(PENDING)
        setContent {
            val dark = when (model.settings.appearance) {
                Appearance.SYSTEM -> isSystemInDarkTheme()
                Appearance.LIGHT -> false
                Appearance.DARK -> true
            }
            // The bars' icons follow the choice, not only the system. Before [Root], whose effect for aerial images has the last word.
            DisposableEffect(dark) {
                val clear = Color.TRANSPARENT
                enableEdgeToEdge(
                    SystemBarStyle.auto(clear, clear) { dark },
                    // The scrims `enableEdgeToEdge` uses itself behind a button bar.
                    SystemBarStyle.auto(Color.argb(0xe6, 0xff, 0xff, 0xff), Color.argb(0x80, 0x1b, 0x1b, 0x1b)) { dark },
                )
                onDispose {}
            }
            LongcutTheme(dark) {
                Root(model)
                val pending = launch.pending
                val ready = model.settings.welcomed && model.regions != null
                LaunchedEffect(pending, ready) {
                    if (pending != null && ready) {
                        launch.pending = null
                        follow(pending)
                    }
                }
            }
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        launch.pending?.let { outState.putParcelable(PENDING, it) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        launch.pending = intent
    }

    private fun follow(intent: Intent) {
        when (intent.action) {
            ACTION_ROUND -> {
                val min = intent.getIntExtra(EXTRA_MINUTES, 0)
                if (min !in ROUND_MINUTES) return
                home()
                model.roundTrip(min)
            }
            Intent.ACTION_VIEW, CarContext.ACTION_NAVIGATE, "android.intent.action.NAVIGATE" -> {
                intent.dataString?.let(::linkCode)?.let { home(); model.openLink(it); return }
                val target = intent.dataString?.let(::parseGeo) ?: return
                val at = target.at
                home()
                when {
                    at == null -> { model.searchText = target.text; model.open(Page.Search()) }
                    target.text == null -> model.goTo(at)
                    else -> model.goTo(Hit(target.text, kind = "point", at = at))
                }
            }
        }
    }

    private fun home() { while (model.pages.size > 1) model.back() }

    override fun onStart() { super.onStart(); model.locate(true); Guide.resume(this) }
    override fun onStop() { model.locate(false); super.onStop() }
}
