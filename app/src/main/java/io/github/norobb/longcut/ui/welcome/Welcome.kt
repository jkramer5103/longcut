package io.github.norobb.longcut.ui.welcome

import android.Manifest
import android.os.Build
import android.content.pm.PackageManager
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearWavyProgressIndicator
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialShapes
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedListItem
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.toPath
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.graphics.shapes.Morph
import androidx.graphics.shapes.RoundedPolygon
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Profile
import io.github.norobb.longcut.data.Like
import io.github.norobb.longcut.data.canLocate
import io.github.norobb.longcut.ui.AppModel
import io.github.norobb.longcut.ui.icon
import io.github.norobb.longcut.ui.label
import io.github.norobb.longcut.ui.regions.RegionActions
import io.github.norobb.longcut.ui.regions.RegionList
import io.github.norobb.longcut.ui.regions.RegionsState
import io.github.norobb.longcut.ui.regions.rememberRegions

private const val STEPS = 4

/** `ASK` = noch nicht gefragt. */
enum class Grant { ASK, GRANTED, DENIED }

data class WelcomeState(
    val step: Int = 0,
    val profile: Profile = Profile.FOOT,
    val likes: Set<Like> = emptySet(),
    val regions: RegionsState = RegionsState(),
    val location: Grant = Grant.ASK,
    /** Null = vor Android 13, dort fragt niemand. */
    val notifications: Grant? = Grant.ASK,
)

class WelcomeActions(
    val step: (Int) -> Unit = {},
    val profile: (Profile) -> Unit = {},
    val like: (Like) -> Unit = {},
    val location: () -> Unit = {},
    val notifications: () -> Unit = {},
    val done: () -> Unit = {},
    val regions: RegionActions = RegionActions(),
)

@Composable
fun WelcomePage(m: AppModel) {
    val ctx = LocalContext.current
    var step by rememberSaveable { mutableIntStateOf(0) }
    var location by rememberSaveable { mutableStateOf(if (canLocate(ctx)) Grant.GRANTED else Grant.ASK) }
    var notifications by rememberSaveable {
        mutableStateOf(
            when {
                Build.VERSION.SDK_INT < 33 -> null
                ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED -> Grant.GRANTED
                else -> Grant.ASK
            },
        )
    }
    val askLocation = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        location = if (canLocate(ctx)) Grant.GRANTED else Grant.DENIED
        if (location == Grant.GRANTED) m.locate(true)
    }
    val askNotifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        notifications = if (it) Grant.GRANTED else Grant.DENIED
    }
    val (regions, regionActions) = rememberRegions(m)
    BackHandler(step > 0) { step-- }
    WelcomeContent(
        WelcomeState(step, m.settings.profile, m.settings.likes, regions, location, notifications),
        WelcomeActions(
            step = { step = it },
            profile = { p -> m.update { it.copy(profile = p) } },
            like = { l -> m.update { it.copy(likes = if (l in it.likes) it.likes - l else it.likes + l) } },
            location = { askLocation.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)) },
            notifications = { if (Build.VERSION.SDK_INT >= 33) askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS) },
            done = { m.update { it.copy(welcomed = true) } },
            regions = regionActions,
        ),
    )
}

@Composable
fun WelcomeContent(s: WelcomeState, a: WelcomeActions) {
    Surface(Modifier.fillMaxSize()) {
        BoxWithConstraints(Modifier.windowInsetsPadding(WindowInsets.safeDrawing)) {
            val wide = maxWidth >= 600.dp && maxWidth > maxHeight
            Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.Center) {
                if (wide) WayArt((s.step + 1f) / STEPS, Modifier.weight(1f).fillMaxHeight().padding(16.dp))
                Column(if (wide) Modifier.weight(1f).fillMaxHeight() else Modifier.widthIn(max = 600.dp).fillMaxSize()) {
                    Header(s.step, a)
                    val move = MaterialTheme.motionScheme.defaultSpatialSpec<androidx.compose.ui.unit.IntOffset>()
                    val fade = MaterialTheme.motionScheme.defaultEffectsSpec<Float>()
                    AnimatedContent(
                        s.step,
                        Modifier.weight(1f),
                        transitionSpec = {
                            val dir = if (targetState > initialState) 1 else -1
                            (slideInHorizontally(move) { dir * it / 4 } + fadeIn(fade)) togetherWith (slideOutHorizontally(move) { -dir * it / 4 } + fadeOut(fade))
                        },
                        label = "step",
                    ) { step ->
                        Column(
                            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 8.dp),
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            when (step) {
                                0 -> ProfileStep(s, a, art = !wide)
                                1 -> LikesStep(s, a)
                                2 -> RegionStep(s, a)
                                else -> PermissionStep(s, a, art = !wide)
                            }
                        }
                    }
                    val next = when {
                        s.step == STEPS - 1 -> R.string.welcome_done
                        s.step == 1 && s.likes.isEmpty() -> R.string.welcome_skip_likes
                        s.step == 2 && s.regions.rows.none { it.installed } -> R.string.welcome_skip_region
                        else -> R.string.welcome_next
                    }
                    Button(
                        onClick = { if (s.step == STEPS - 1) a.done() else a.step(s.step + 1) },
                        shapes = ButtonDefaults.shapes(),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 12.dp).heightIn(min = ButtonDefaults.MediumContainerHeight),
                    ) { Text(stringResource(next), style = MaterialTheme.typography.titleMediumEmphasized, textAlign = TextAlign.Center) }
                }
            }
        }
    }
}

@Composable
private fun Header(step: Int, a: WelcomeActions) {
    Row(Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = 12.dp, end = 24.dp), verticalAlignment = Alignment.CenterVertically) {
        if (step > 0) IconButton(onClick = { a.step(step - 1) }) { Icon(painterResource(R.drawable.ic_back), stringResource(R.string.back)) }
        else Spacer(Modifier.size(12.dp))
        val label = stringResource(R.string.welcome_step, step + 1, STEPS)
        val progress by animateFloatAsState((step + 1f) / STEPS, MaterialTheme.motionScheme.slowSpatialSpec(), label = "progress")
        LinearWavyProgressIndicator(
            progress = { progress.coerceIn(0f, 1f) },
            modifier = Modifier.weight(1f).padding(start = 8.dp).semantics { contentDescription = label },
            amplitude = { 1f },
        )
    }
}

@Composable
private fun Head(title: Int, body: Int) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        // Quer ist die Höhe knapp.
        val low = LocalConfiguration.current.screenHeightDp < 500
        val style = if (low) MaterialTheme.typography.headlineSmallEmphasized else MaterialTheme.typography.headlineLargeEmphasized
        Text(stringResource(title), Modifier.semantics { heading() }, style = style)
        Text(stringResource(body), style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun ProfileStep(s: WelcomeState, a: WelcomeActions, art: Boolean) {
    // Bei großer Schrift räumt das Bild Platz für die Auswahl.
    if (art) WayArt(1f, Modifier.fillMaxWidth().aspectRatio(if (LocalDensity.current.fontScale > 1.3f) 2.2f else 1.25f))
    Head(R.string.welcome_profile_title, R.string.welcome_profile_body)
    Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(ListItemDefaults.SegmentedGap)) {
        Profile.entries.forEachIndexed { i, p ->
            val on = p == s.profile
            SegmentedListItem(
                selected = on,
                onClick = { a.profile(p) },
                shapes = ListItemDefaults.segmentedShapes(i, Profile.entries.size),
                colors = ListItemDefaults.segmentedColors(containerColor = MaterialTheme.colorScheme.surfaceContainer),
                leadingContent = { Icon(painterResource(p.icon), null) },
                trailingContent = { if (on) Icon(painterResource(R.drawable.ic_check), null) else Spacer(Modifier.size(24.dp)) },
            ) { Text(stringResource(p.label), style = MaterialTheme.typography.titleLarge) }
        }
    }
}

private val Like.shape: RoundedPolygon
    get() = when (this) {
        Like.SEA -> MaterialShapes.SoftBurst
        Like.GREEN -> MaterialShapes.Clover4Leaf
        Like.HISTORIC -> MaterialShapes.Arch
        Like.VIEW -> MaterialShapes.Sunny
        Like.QUIET -> MaterialShapes.Cookie4Sided
        Like.SHADE -> MaterialShapes.SemiCircle
    }

@Composable
private fun LikesStep(s: WelcomeState, a: WelcomeActions) {
    Head(R.string.welcome_likes_title, R.string.welcome_likes_body)
    BoxWithConstraints {
        // Große Schrift braucht breitere Spalten, sonst brechen die Wörter.
        val cols = (maxWidth / (104.dp * LocalDensity.current.fontScale)).toInt().coerceIn(1, 3).let { if (it == 1) 2 else it }
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Like.entries.chunked(cols).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEach { LikeTile(it, it in s.likes, { a.like(it) }, Modifier.weight(1f)) }
                    repeat(cols - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun LikeTile(like: Like, on: Boolean, toggle: () -> Unit, modifier: Modifier) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val morph = remember(like) { Morph(MaterialShapes.Circle, like.shape) }
    val shape by animateFloatAsState(if (on) 1f else 0f, MaterialTheme.motionScheme.defaultSpatialSpec(), label = "morph")
    val scale by animateFloatAsState(if (pressed) 0.88f else 1f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "press")
    val c = MaterialTheme.colorScheme
    val fill = if (on) c.primary else c.surfaceContainerHighest
    Column(
        modifier.toggleable(on, source, indication = null, role = Role.Checkbox) { toggle() },
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(Modifier.widthIn(max = 112.dp).fillMaxWidth().aspectRatio(1f).padding(4.dp), Alignment.Center) {
            Box(
                Modifier.fillMaxSize().drawBehind {
                    val path = morph.toPath(shape)
                    scale(scale, scale) { scale(size.width, size.height, Offset.Zero) { drawPath(path, fill) } }
                },
            )
            Icon(painterResource(like.icon), null, Modifier.size(36.dp), tint = if (on) c.onPrimary else c.onSurfaceVariant)
            if (on) Box(Modifier.align(Alignment.TopEnd).size(28.dp).background(c.tertiaryContainer, CircleShape), Alignment.Center) {
                Icon(painterResource(R.drawable.ic_check), null, Modifier.size(20.dp), tint = c.onTertiaryContainer)
            }
        }
        Text(
            stringResource(like.label),
            style = if (on) MaterialTheme.typography.labelLargeEmphasized else MaterialTheme.typography.labelLarge,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun RegionStep(s: WelcomeState, a: WelcomeActions) {
    Head(R.string.welcome_region_title, R.string.welcome_region_body)
    RegionList(s.regions, a.regions)
    if (s.regions.rows.none { it.installed }) Text(stringResource(R.string.welcome_region_without), style = MaterialTheme.typography.bodyMedium)
}

@Composable
private fun PermissionStep(s: WelcomeState, a: WelcomeActions, art: Boolean) {
    if (art) WayArt(1f, Modifier.fillMaxWidth().aspectRatio(1.8f))
    Head(R.string.welcome_permission_title, R.string.welcome_permission_body)
    Permission(R.drawable.ic_locate, R.string.welcome_location, R.string.welcome_location_why, R.string.welcome_location_allow, R.string.welcome_location_denied, s.location, a.location)
    s.notifications?.let {
        Permission(R.drawable.ic_bell, R.string.welcome_notify, R.string.welcome_notify_why, R.string.welcome_notify_allow, R.string.welcome_notify_denied, it, a.notifications)
    }
}

@Composable
private fun Permission(icon: Int, title: Int, why: Int, allow: Int, denied: Int, grant: Grant, ask: () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        Icon(painterResource(icon), null, Modifier.padding(top = 2.dp), tint = MaterialTheme.colorScheme.primary)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(title), style = MaterialTheme.typography.titleMediumEmphasized)
            Text(stringResource(if (grant == Grant.DENIED) denied else why), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (grant == Grant.GRANTED) Row(Modifier.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(R.drawable.ic_check), null, Modifier.padding(end = 8.dp))
                Text(stringResource(R.string.welcome_granted), style = MaterialTheme.typography.labelLargeEmphasized)
            } else if (grant == Grant.ASK) {
                FilledTonalButton(onClick = ask, shapes = ButtonDefaults.shapes()) { Text(stringResource(allow)) }
            }
        }
    }
}
