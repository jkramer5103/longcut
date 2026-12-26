package io.github.norobb.longcut.ui.sign

import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.ui.Sign
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth

private val Box12 = RoundedCornerShape(12.dp)
private val Box14 = RoundedCornerShape(14.dp)

/** Alles, was nicht irgendwohin führt: umrandet, ohne Schatten. `danger` für Löschen und Beenden. */
@Composable
fun PlainButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, danger: Boolean = false, filled: Boolean = false, content: @Composable RowScope.() -> Unit) {
    val ink = if (danger) Sign.rowan else Sign.ink
    val on = if (filled) Sign.ground else ink
    Row(
        modifier.alpha(if (enabled) 1f else 0.45f).clip(Box12).background(if (filled) ink else Color.Transparent)
            .then(if (filled) Modifier else Modifier.border(BorderStroke(2.dp, ink), Box12))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .defaultMinSize(minHeight = 52.dp).padding(horizontal = 18.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalContentColor provides on, LocalTextStyle provides MaterialTheme.typography.labelLarge.copy(textAlign = TextAlign.Center)) { content() }
    }
}

/** Quadratische Taste auf der Karte. */
@Composable
fun MapButton(@DrawableRes icon: Int, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, size: Dp = 56.dp, active: Boolean = false, tint: Color = Sign.ink, turn: Float = 0f) {
    Box(
        modifier.hardShadow(Box14).clip(Box14).background(if (active) Sign.ink else Sign.sheet).clickable(role = Role.Button, onClick = onClick).size(size),
        Alignment.Center,
    ) { Icon(painterResource(icon), label, Modifier.size(26.dp).rotate(turn), tint = if (active) Sign.ground else tint) }
}

/** Symboltaste ohne Fläche, z. B. Zurück. */
@Composable
fun IconTap(@DrawableRes icon: Int, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, tint: Color = Sign.ink, enabled: Boolean = true) {
    Box(
        modifier.minimumInteractiveComponentSize().alpha(if (enabled) 1f else 0.35f).clip(Box12).clickable(enabled = enabled, role = Role.Button, onClick = onClick).size(48.dp),
        Alignment.Center,
    ) { Icon(painterResource(icon), label, Modifier.size(26.dp), tint = tint) }
}

data class Option<T>(val value: T, val label: String, @param:DrawableRes val icon: Int? = null)

/**
 * Eine Wahl aus wenigen: Leiste aus Brettern, das gewählte steht dunkel hervor.
 * [stacked] setzt das Symbol über das Wort, [column] die Bretter untereinander (große Schrift).
 */
@Composable
fun <T> Picker(
    options: List<Option<T>>, selected: T, onSelect: (T) -> Unit, modifier: Modifier = Modifier,
    iconsOnly: Boolean = false, stacked: Boolean = false, column: Boolean = false,
) {
    val frame = modifier.selectableGroup().clip(Box12).background(Sign.sheetHigh).padding(4.dp)
    val board: @Composable (Option<T>, Modifier) -> Unit = { o, place ->
        val on = o.value == selected
        val bg by animateColorAsState(if (on) Sign.ink else Sign.sheetHigh, sheetSpring(), label = "Wahl")
        val fg by animateColorAsState(if (on) Sign.ground else Sign.ink, sheetSpring(), label = "Schrift")
        val face = place.clip(RoundedCornerShape(9.dp)).background(bg).selectable(on, role = Role.RadioButton) { onSelect(o.value) }
            .defaultMinSize(minHeight = 48.dp).padding(horizontal = 4.dp, vertical = 8.dp)
        val inner: @Composable () -> Unit = {
            o.icon?.let { Icon(painterResource(it), if (iconsOnly) o.label else null, Modifier.size(24.dp), tint = fg) }
            if (!iconsOnly) Text(o.label, color = fg, style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center)
        }
        if (stacked) Column(face, Arrangement.spacedBy(4.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) { inner() }
        else Row(face, Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { inner() }
    }
    if (column) Column(frame, Arrangement.spacedBy(4.dp)) { options.forEach { board(it, Modifier.fillMaxWidth()) } }
    else Row(frame, Arrangement.spacedBy(4.dp)) { options.forEach { board(it, Modifier.weight(1f)) } }
}

/** An/Aus: das kleine Schild wandert und zeigt auf „an“. Die Zeile selbst ist die Tippfläche. */
@Composable
fun SwitchMark(on: Boolean, modifier: Modifier = Modifier) {
    val t by animateFloatAsState(if (on) 1f else 0f, plateSpring(), label = "Schalter")
    val track by animateColorAsState(if (on) Sign.ink else Sign.sheetHigh, sheetSpring(), label = "Bahn")
    val thumb = if (on) Sign.blaze else Sign.post
    Canvas(modifier.size(56.dp, 32.dp)) {
        drawRoundRect(track, cornerRadius = CornerRadius(9.dp.toPx()))
        val pad = 5.dp.toPx()
        val w = 24.dp.toPx()
        translate(pad + (size.width - 2 * pad - w) * t, pad) {
            drawOutline(PlateShape(1f - t.coerceIn(0f, 1f), t.coerceIn(0f, 1f), corner = 4.dp).createOutline(Size(w, size.height - 2 * pad), layoutDirection, this), thumb)
        }
    }
}

@Composable
fun SwitchRow(label: String, on: Boolean, onChange: (Boolean) -> Unit, modifier: Modifier = Modifier, detail: String? = null) {
    Row(
        modifier.toggleable(on, role = Role.Switch, onValueChange = onChange).defaultMinSize(minHeight = 64.dp).padding(vertical = 10.dp),
        Arrangement.spacedBy(16.dp), Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(label, style = MaterialTheme.typography.titleMedium)
            detail?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = Sign.post) }
        }
        SwitchMark(on)
    }
}
