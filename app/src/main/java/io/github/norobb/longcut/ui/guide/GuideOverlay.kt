package io.github.norobb.longcut.ui.guide

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FilledTonalIconToggleButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.LinearWavyProgressIndicator
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialShapes
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.toPath
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.graphics.shapes.Morph
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.core.Step
import io.github.norobb.longcut.core.Turn
import io.github.norobb.longcut.map.FollowLogic
import io.github.norobb.longcut.map.MapState
import io.github.norobb.longcut.map.Travel
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.nav.GuideState
import io.github.norobb.longcut.nav.instruction
import io.github.norobb.longcut.nav.segAt
import io.github.norobb.longcut.nav.turnText
import io.github.norobb.longcut.nav.wayBack
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.clock
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.ui.icon
import io.github.norobb.longcut.ui.minutes
import io.github.norobb.longcut.ui.placeIcon
import kotlinx.coroutines.delay

/** Ab diesem Abstand verwandelt sich die Form und die Welle läuft voll. */
private const val APPROACH_M = 150.0
private const val NOW_M = 20.0

/** Durchsichtig über der Karte, solange eine Führung läuft. */
@Composable
fun GuideOverlay(m: AppModel, map: MapState) {
    val state by Guide.state.collectAsState()
    val following by Guide.following.collectAsState()
    val s = state ?: return
    val ctx = LocalContext.current
    val view = LocalView.current
    DisposableEffect(view) {
        view.keepScreenOn = true
        onDispose { view.keepScreenOn = false }
    }
    // Ohne Erlaubnis läuft die Führung trotzdem, nur ohne sichtbare Benachrichtigung.
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}
    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= 33 && ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            ask.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    var inset by remember { mutableStateOf<List<Int>?>(null) }
    FollowCamera(map, s, following, inset)
    GuideContent(
        s, following,
        onVoice = { on -> Guide.voice(on); m.update { it.copy(voice = on) } },
        onStop = { Guide.stop(ctx) },
        onCenter = { Guide.following.value = true },
        onInset = { inset = it },
    )
}

/** Kamera mit Blickrichtung; `inset` hält die Position im unteren Drittel, die Haltung bestimmt [FollowLogic]. */
@Composable
fun FollowCamera(map: MapState, s: GuideState, following: Boolean, inset: List<Int>?) {
    val v = s.view
    val at = v?.let { if (it.offRoute) s.fix?.at ?: it.at else it.at }
    val logic = remember { FollowLogic() }
    val ctx = LocalContext.current
    DisposableEffect(map) {
        map.guiding = true
        onDispose {
            map.guiding = false
            map.inset = intArrayOf(0, 0, 0, 0)
            map.center?.let { map.go(it, bearing = 0.0, tilt = 0.0) }
        }
    }
    LaunchedEffect(at, s.heading, v?.stepDistM, following, inset) {
        if (!following || v == null || at == null || inset == null) return@LaunchedEffect
        // MapState.go vor dem Laden der Karte läuft in eine Endlosrekursion (LongcutMap.kt); deshalb warten.
        while (map.center == null) delay(100)
        map.inset = inset.toIntArray()
        val turn = s.session.route.steps.getOrNull(v.step)?.turn
        val shot = logic.next(
            travel(s.session.profile), s.fix?.speed, s.heading,
            v.stepDistM.takeUnless { v.offRoute || turn == null || turn == Turn.STRAIGHT || turn == Turn.DEPART },
            v.step, map.aheadDp, at[0],
        )
        // „Animationen entfernen“: die Kamera springt, statt zu schwenken.
        val still = Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        map.go(at, zoom = shot.zoom, bearing = shot.bearing, tilt = shot.tilt, ms = if (still) 0 else 900)
    }
}

/** Über den Namen, damit ein neues Fortbewegungsmittel im Kern hier nichts bricht. */
private fun travel(p: Profile) = when (p.name) {
    "FOOT" -> Travel.FOOT
    "CAR" -> Travel.CAR
    else -> Travel.WHEELS
}

@Composable
fun GuideContent(
    s: GuideState,
    following: Boolean,
    onVoice: (Boolean) -> Unit,
    onStop: () -> Unit,
    onCenter: () -> Unit,
    onInset: (List<Int>) -> Unit = {},
    now: Long = System.currentTimeMillis(),
    armed: Boolean = false,
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val land = maxWidth > maxHeight
        // Handy quer: wenig Höhe, also Anzeige nebeneinander und alles eine Nummer kleiner.
        val low = maxHeight < 500.dp
        val density = LocalDensity.current
        val w = with(density) { maxWidth.roundToPx() }
        val h = with(density) { maxHeight.roundToPx() }
        var top by remember { mutableStateOf(IntSize.Zero) }
        var bottom by remember { mutableStateOf(IntSize.Zero) }
        LaunchedEffect(w, h, top, bottom) {
            if (top == IntSize.Zero || bottom == IntSize.Zero) return@LaunchedEffect
            val left = if (land) maxOf(top.width, bottom.width) else 0
            val up = if (land) 0 else top.height
            val down = if (land) 0 else bottom.height
            // Oben zusätzlich 40 % der freien Höhe: so rutscht die Bildmitte nach unten.
            onInset(listOf(left, up + ((h - up - down).coerceAtLeast(0) * 0.4f).toInt(), 0, down))
        }
        val column = if (land) Modifier.width(minOf(maxWidth * 0.48f, 400.dp)).fillMaxHeight() else Modifier.fillMaxSize()
        Column(column, verticalArrangement = Arrangement.SpaceBetween, horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.weight(1f, fill = false).widthIn(max = 600.dp).onSizeChanged { top = it }) { Banner(s, land, low) }
            Column(Modifier.widthIn(max = 600.dp).onSizeChanged { bottom = it }, horizontalAlignment = Alignment.CenterHorizontally) {
                if (!land) Extras(s, following, onCenter)
                Controls(s, land, low, now, armed, onVoice, onStop)
            }
        }
        // Quer ist links kein Platz mehr: Hinweise und Zentrieren liegen rechts unten auf der Karte.
        if (land) Box(Modifier.align(Alignment.BottomEnd).windowInsetsPadding(WindowInsets.safeDrawing).widthIn(max = 320.dp)) {
            Column(horizontalAlignment = Alignment.End) { Extras(s, following, onCenter) }
        }
    }
}

/** Die große Anzeige oben: was als Nächstes zu tun ist. */
@Composable
private fun Banner(s: GuideState, land: Boolean, low: Boolean) {
    val res = LocalContext.current.resources
    val v = s.view
    val route = s.session.route
    val step = v?.let { route.steps.getOrNull(it.step) }
    val off = v?.offRoute == true
    val now = v != null && !off && v.stepDistM < NOW_M
    val c = MaterialTheme.colorScheme
    val (bg, fg) = when {
        off || s.rerouting -> c.tertiary to c.onTertiary
        // „Jetzt“ kippt die Farben, damit man es auch aus dem Augenwinkel sieht.
        now -> c.inverseSurface to c.inverseOnSurface
        else -> c.primary to c.onPrimary
    }
    val corner = 36.dp
    Surface(
        color = bg,
        contentColor = fg,
        shape = if (land) RoundedCornerShape(topEnd = 0.dp, bottomEnd = corner) else RoundedCornerShape(bottomStart = corner, bottomEnd = corner),
        shadowElevation = 6.dp,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            Modifier.verticalScroll(rememberScrollState())
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + if (land) WindowInsetsSides.Start else WindowInsetsSides.Horizontal))
                .padding(horizontal = 20.dp, vertical = if (low) 8.dp else 16.dp),
            verticalArrangement = Arrangement.spacedBy(if (low) 4.dp else 8.dp),
        ) {
            when {
                v == null -> Message(stringResource(R.string.guide_waiting), fg) { LoadingIndicator(Modifier.size(72.dp), color = fg) }
                s.rerouting -> Message(stringResource(R.string.guide_rerouting), fg) { LoadingIndicator(Modifier.size(72.dp), color = fg) }
                off -> {
                    val angle = wayBack(route.line, s.fix?.at ?: v.at, s.heading).toFloat()
                    Maneuver(
                        R.drawable.ic_t_straight, angle, 0f, bg, fg, res.distance(v.offM),
                        stringResource(R.string.guide_off_route), stringResource(R.string.guide_way_back), low,
                    )
                }
                step != null -> {
                    val near = (1 - (v.stepDistM - NOW_M) / (APPROACH_M - NOW_M)).toFloat().coerceIn(0f, 1f)
                    Maneuver(
                        step.turn.icon, 0f, near, bg, fg, if (now) stringResource(R.string.guide_now) else res.distance(v.stepDistM),
                        res.turnText(step), street(step), low,
                    )
                    if (v.stepDistM < APPROACH_M && !now) {
                        val p by animateFloatAsState(near, MaterialTheme.motionScheme.slowSpatialSpec(), label = "approach")
                        LinearWavyProgressIndicator(
                            { p.coerceIn(0f, 1f) },
                            Modifier.fillMaxWidth().height(14.dp).semantics { contentDescription = res.instruction(step) },
                            color = fg,
                            trackColor = fg.copy(alpha = 0.3f),
                        )
                    }
                    route.steps.getOrNull(v.step + 1)?.takeIf { it.m - step.m < 60 }?.let { Then(it) }
                }
            }
            if (v != null && !off) here(s)?.let { Strip(R.drawable.ic_warning, stringResource(it), fg) }
            if (s.weakGps) Strip(R.drawable.ic_gps, stringResource(R.string.guide_weak_gps), fg)
        }
    }
}

private fun street(step: Step) = if (step.turn == Turn.ARRIVE) "" else step.name

/** Schieben oder Treppe auf dem Stück, auf dem man gerade ist. */
private fun here(s: GuideState): Int? {
    val seg = segAt(s.session.route, s.view?.state?.m ?: return null) ?: return null
    return when {
        seg.steps -> if (s.session.profile == Profile.FOOT) R.string.guide_here_steps else R.string.guide_here_steps_carry
        seg.push -> R.string.guide_here_push
        else -> null
    }
}

/** Zahlen, die schon riesig sind, wachsen mit der Schrift nur begrenzt, sonst brechen sie mitten im Wort. */
@Composable
private fun Capped(max: Float, content: @Composable () -> Unit) {
    val d = LocalDensity.current
    androidx.compose.runtime.CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, max)), content = content)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Maneuver(icon: Int, angle: Float, near: Float, bg: Color, fg: Color, big: String, action: String, detail: String, low: Boolean) {
    val symbol = @Composable {
        // Von der Kreisform zum Keks: je näher die Abbiegung, desto kantiger und auffälliger.
        val morph = remember { Morph(MaterialShapes.Circle, MaterialShapes.Cookie9Sided) }
        val p by animateFloatAsState(near, MaterialTheme.motionScheme.defaultSpatialSpec(), label = "shape")
        Box(
            Modifier.size(if (low) 80.dp else 104.dp).drawWithCache {
                val path = morph.toPath(p.coerceIn(0f, 1f)).apply { transform(Matrix().apply { scale(size.width, size.height) }) }
                onDrawBehind { drawPath(path, fg) }
            },
            contentAlignment = Alignment.Center,
        ) { Icon(painterResource(icon), null, Modifier.size(if (low) 60.dp else 78.dp).rotate(angle), tint = bg) }
    }
    val distance = @Composable {
        Capped(if (low) 1.1f else 1.3f) {
            val size = if (low) 44.sp else 60.sp
            Text(big, style = MaterialTheme.typography.displayLargeEmphasized.copy(fontSize = size, lineHeight = size * 1.1f))
        }
    }
    // Nur Richtung und Straße melden sich selbst; die Entfernung ändert sich jede Sekunde.
    val words = @Composable {
        Column(Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite; heading() }) {
            Capped(if (low) 1.2f else 1.5f) {
                Text(action, style = if (low) MaterialTheme.typography.titleLargeEmphasized else MaterialTheme.typography.headlineMediumEmphasized)
                if (detail.isNotEmpty()) Text(detail, style = if (low) MaterialTheme.typography.titleMedium else MaterialTheme.typography.headlineSmall)
            }
        }
    }
    if (low) Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
        symbol()
        Column { distance(); words() }
    } else {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp), itemVerticalAlignment = Alignment.CenterVertically) {
            symbol()
            distance()
        }
        words()
    }
}

@Composable
private fun Message(text: String, fg: Color, indicator: @Composable () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        indicator()
        Text(text, Modifier.semantics { liveRegion = LiveRegionMode.Polite; heading() }, color = fg, style = MaterialTheme.typography.headlineSmallEmphasized)
    }
}

@Composable
private fun Then(next: Step) {
    val res = LocalContext.current.resources
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.semantics(mergeDescendants = true) {}) {
        Text(stringResource(R.string.guide_then), style = MaterialTheme.typography.titleMedium)
        Icon(painterResource(next.turn.icon), null, Modifier.size(32.dp))
        Text(res.turnText(next), style = MaterialTheme.typography.titleMediumEmphasized)
    }
}

@Composable
private fun Strip(icon: Int, text: String, fg: Color) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
    ) {
        Icon(painterResource(icon), null, Modifier.size(28.dp), tint = fg)
        Text(text, color = fg, style = MaterialTheme.typography.titleMediumEmphasized)
    }
}

/** Über der Bedienleiste: schöner Punkt voraus und „Zentrieren“. */
@Composable
private fun Extras(s: GuideState, following: Boolean, onCenter: () -> Unit) {
    val res = LocalContext.current.resources
    val m = s.view?.takeIf { !it.offRoute }?.state?.m
    val poi = m?.let { at -> s.session.route.pois.firstOrNull { it.name.isNotBlank() && it.m - at in 0.0..120.0 } }
    Column(Modifier.padding(12.dp), horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (!following) ExtendedFloatingActionButton(
            onClick = onCenter,
            icon = { Icon(painterResource(R.drawable.ic_locate), null) },
            text = { Text(stringResource(R.string.guide_center)) },
        )
        if (poi != null) Surface(color = MaterialTheme.colorScheme.tertiaryContainer, shape = RoundedCornerShape(28.dp), shadowElevation = 3.dp) {
            Row(
                Modifier.padding(horizontal = 20.dp, vertical = 12.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Icon(painterResource(placeIcon(poi.kind)), null, Modifier.size(32.dp))
                Column {
                    Text(poi.name, style = MaterialTheme.typography.titleMediumEmphasized)
                    Text(stringResource(R.string.guide_poi_in, res.distance(poi.m - m!!)), style = MaterialTheme.typography.bodyLarge)
                }
            }
        }
    }
}

/** Unten in Daumennähe: wie weit noch, Ton, Beenden. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Controls(s: GuideState, land: Boolean, low: Boolean, now: Long, armedAtStart: Boolean, onVoice: (Boolean) -> Unit, onStop: () -> Unit) {
    val ctx = LocalContext.current
    val res = ctx.resources
    var armed by remember { mutableStateOf(armedAtStart) }
    val a11y = LocalAccessibilityManager.current
    LaunchedEffect(armed) {
        if (!armed || armedAtStart) return@LaunchedEffect
        // Wer mit Screenreader bedient, braucht länger als vier Sekunden.
        delay(a11y?.calculateRecommendedTimeoutMillis(4_000, containsIcons = true, containsText = true, containsControls = true) ?: 4_000)
        armed = false
    }
    val corner = 32.dp
    Surface(
        color = MaterialTheme.colorScheme.surfaceContainer,
        shape = if (land) RoundedCornerShape(topEnd = corner) else RoundedCornerShape(topStart = corner, topEnd = corner),
        shadowElevation = 6.dp,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + if (land) WindowInsetsSides.Start else WindowInsetsSides.Horizontal))
                .padding(horizontal = 20.dp, vertical = if (low) 8.dp else 16.dp),
            verticalArrangement = Arrangement.spacedBy(if (low) 4.dp else 16.dp),
        ) {
            s.view?.let { v ->
                Capped(if (low) 1.1f else 1.4f) {
                    FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Stat(res.minutes(v.leftS), stringResource(R.string.guide_left_time), low)
                        Stat(clock(ctx, now + (v.leftS * 1000).toLong()), stringResource(R.string.guide_arrival), low)
                        Stat(res.distance(v.leftM), stringResource(R.string.guide_left_dist), low)
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                val voice = stringResource(if (s.voice) R.string.guide_voice_off else R.string.guide_voice_on)
                FilledTonalIconToggleButton(
                    checked = s.voice,
                    onCheckedChange = onVoice,
                    shapes = IconButtonDefaults.toggleableShapes(),
                    modifier = Modifier.size(if (low) 48.dp else 64.dp),
                ) { Icon(painterResource(if (s.voice) R.drawable.ic_voice else R.drawable.ic_mute), voice, Modifier.size(30.dp)) }
                Spacer(Modifier.weight(1f))
                // Zwei Tipps: Der erste verwandelt den Knopf nur, damit die Hosentasche nichts beendet.
                Button(
                    onClick = { if (armed) onStop() else armed = true },
                    shapes = ButtonDefaults.shapes(),
                    colors = if (armed) ButtonDefaults.buttonColors(MaterialTheme.colorScheme.error, MaterialTheme.colorScheme.onError)
                    else ButtonDefaults.buttonColors(MaterialTheme.colorScheme.errorContainer, MaterialTheme.colorScheme.onErrorContainer),
                    contentPadding = ButtonDefaults.MediumContentPadding,
                    modifier = Modifier.heightIn(min = if (low) 48.dp else 64.dp).animateContentSize(MaterialTheme.motionScheme.fastSpatialSpec())
                        .then(if (armed) Modifier.fillMaxWidth() else Modifier.widthIn(min = 140.dp))
                        .semantics { liveRegion = LiveRegionMode.Polite },
                ) {
                    Icon(painterResource(R.drawable.ic_close), null, Modifier.size(24.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(stringResource(if (armed) R.string.guide_end_confirm else R.string.guide_end), style = MaterialTheme.typography.titleMediumEmphasized)
                }
            }
        }
    }
}

@Composable
private fun Stat(value: String, label: String, low: Boolean) {
    Column(Modifier.semantics(mergeDescendants = true) {}) {
        Text(value, style = if (low) MaterialTheme.typography.titleLargeEmphasized else MaterialTheme.typography.headlineMediumEmphasized, maxLines = 1)
        Text(label, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
