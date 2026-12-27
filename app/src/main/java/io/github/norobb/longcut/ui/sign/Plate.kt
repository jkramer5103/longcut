package io.github.norobb.longcut.ui.sign

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.background
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.ui.Sign
import kotlin.math.hypot
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.layout.fillMaxWidth
import io.github.norobb.longcut.core.Kind

/** Wohin die Spitze zeigt. NONE ist ein schlichtes Brett. */
enum class Point { LEFT, RIGHT, AHEAD, NONE }

/** Tiefe der Spitze im Verhältnis zur Höhe. */
const val POINT_DEPTH = 0.28f

/** Federn aus der Designsprache: Schilder schwingen, Blätter und Listen kaum. */
fun <T> plateSpring() = spring<T>(dampingRatio = 0.62f, stiffness = 380f)
fun <T> sheetSpring() = spring<T>(dampingRatio = 0.9f, stiffness = 700f)

/** Vieleck mit gerundeten Ecken; auf gerader Strecke liegende Punkte bleiben unsichtbar. */
internal fun roundedPath(p: List<Offset>, r: Float) = Path().apply {
    for (i in p.indices) {
        val c = p[i]
        fun toward(o: Offset): Offset {
            val d = hypot(o.x - c.x, o.y - c.y)
            return if (d == 0f) c else c + (o - c) * (minOf(r, d / 2) / d)
        }
        val a = toward(p[(i + p.size - 1) % p.size])
        val b = toward(p[(i + 1) % p.size])
        if (i == 0) moveTo(a.x, a.y) else lineTo(a.x, a.y)
        quadraticTo(c.x, c.y, b.x, b.y)
    }
    close()
}

/** Schild: je Seite 0..1, wie weit die Spitze herausragt. Links und rechts sind Richtungen, sie spiegeln sich nicht mit der Schrift. */
class PlateShape(private val left: Float, private val right: Float, private val top: Float = 0f, private val corner: Dp = 6.dp) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val (w, h) = size
        val d = minOf(h * POINT_DEPTH, w * 0.4f)
        val x0 = left.coerceAtLeast(0f) * d
        val x1 = w - right.coerceAtLeast(0f) * d
        val y0 = top.coerceAtLeast(0f) * d
        val mid = (y0 + h) / 2
        return Outline.Generic(
            roundedPath(
                listOf(Offset(x0, y0), Offset((x0 + x1) / 2, 0f), Offset(x1, y0), Offset(w, mid).takeIf { right > 0.01f } ?: Offset(x1, mid), Offset(x1, h), Offset(x0, h), Offset(0f, mid).takeIf { left > 0.01f } ?: Offset(x0, mid)),
                with(density) { corner.toPx() },
            ),
        )
    }
    override fun equals(other: Any?) = other is PlateShape && other.left == left && other.right == right && other.top == top && other.corner == corner
    override fun hashCode() = ((left * 31 + right) * 31 + top).hashCode()
}

/** Die Spitze wandert per Feder auf die neue Seite: Kennzeichen 1 der Designsprache. */
@Composable
fun rememberPlateShape(point: Point): PlateShape {
    val l by animateFloatAsState(if (point == Point.LEFT) 1f else 0f, plateSpring(), label = "links")
    val r by animateFloatAsState(if (point == Point.RIGHT) 1f else 0f, plateSpring(), label = "rechts")
    val t by animateFloatAsState(if (point == Point.AHEAD) 1f else 0f, plateSpring(), label = "geradeaus")
    return PlateShape(l, r, t)
}

/** Kurzer, harter Schatten wie bei einem Brett am Pfosten. */
@Composable
fun Modifier.hardShadow(shape: Shape): Modifier {
    val c = Color(0xFF15181A).copy(alpha = if (Sign.dark) 0.5f else 0.18f)
    return drawBehind { translate(top = 2.dp.toPx()) { drawOutline(shape.createOutline(size, layoutDirection, this), c) } }
}

/** Nur für etwas, das irgendwohin führt. Einstellungen, Dialoge und Listen sind schlichter Grund. */
@Composable
fun Plate(
    modifier: Modifier = Modifier,
    point: Point = Point.RIGHT,
    color: Color = Sign.blaze,
    contentColor: Color = Sign.onBlaze,
    onClick: (() -> Unit)? = null,
    onClickLabel: String? = null,
    padding: PaddingValues = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
    /** Nicht null = eines von mehreren zur Wahl; wird als Auswahlknopf vorgelesen. */
    selected: Boolean? = null,
    content: @Composable RowScope.() -> Unit,
) {
    val shape = rememberPlateShape(point)
    val press = remember { MutableInteractionSource() }
    val down by press.collectIsPressedAsState()
    val push by animateFloatAsState(if (down) 2f else 0f, plateSpring(), label = "druck")
    // Platz für die Spitze gehört zum Schild, nicht zum Inhalt.
    val tip = 14.dp
    Row(
        modifier.offset(y = push.dp).hardShadow(shape).clip(shape).background(color)
            .then(
                when {
                    onClick == null -> Modifier
                    selected != null -> Modifier.selectable(selected, press, ripple(), role = Role.RadioButton, onClick = onClick)
                    else -> Modifier.clickable(press, ripple(), onClickLabel = onClickLabel, role = Role.Button, onClick = onClick)
                },
            )
            .defaultMinSize(minHeight = if (selected == null) 56.dp else 48.dp)
            .padding(start = if (point == Point.LEFT) tip else 0.dp, end = if (point == Point.RIGHT) tip else 0.dp, top = if (point == Point.AHEAD) tip else 0.dp)
            .padding(padding),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalContentColor provides contentColor, LocalTextStyle provides MaterialTheme.typography.titleLarge) { content() }
    }
}

/** Kennzeichen 2: Schilder fallen nacheinander an den Pfosten und pendeln aus. `key` neu = neu einhängen. */
@Composable
fun Modifier.swingIn(index: Int, key: Any?): Modifier {
    val t = remember(key) { Animatable(0f) }
    LaunchedEffect(key) {
        kotlinx.coroutines.delay(index * 90L)
        t.animateTo(1f, plateSpring())
    }
    return graphicsLayer {
        val x = 1f - t.value
        alpha = (t.value * 3).coerceIn(0f, 1f)
        translationY = -28.dp.toPx() * x
        rotationZ = -2.5f * x
        transformOrigin = TransformOrigin(0f, 0.5f)
    }
}

/** Wahl einer Route: Schild mit Wegzeichen am Pfosten, das gewählte ist gelb und zeigt los. */
@Composable
fun KindPlate(kind: Kind, on: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, compact: Boolean = false, content: @Composable RowScope.() -> Unit) {
    Plate(
        modifier.fillMaxWidth().padding(start = 14.dp),
        point = if (on) Point.RIGHT else Point.NONE,
        color = if (on) Sign.blaze else Sign.sheetHigh,
        contentColor = if (on) Sign.onBlaze else Sign.ink,
        onClick = onClick,
        selected = on,
        padding = PaddingValues(horizontal = 16.dp, vertical = if (compact) 6.dp else 12.dp),
    ) {
        Blaze(kind, color = LocalContentColor.current)
        content()
    }
}
