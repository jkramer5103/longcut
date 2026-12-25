package io.github.norobb.longcut.ui.route

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonGroupDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.ToggleButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.ui.welcome.DescribeWay
import io.github.norobb.longcut.core.Route
import io.github.norobb.longcut.ui.Plan
import io.github.norobb.longcut.ui.clock
import io.github.norobb.longcut.ui.distance
import io.github.norobb.longcut.ui.minutes
import io.github.norobb.longcut.ui.Sign
import io.github.norobb.longcut.ui.beautyColor
import kotlinx.coroutines.launch

private val DURATIONS = listOf(30, 60, 90)

@Composable
internal fun RoundChoice(min: Int, round: (Int) -> Unit) {
    val group = stringResource(R.string.route_duration)
    Row(
        Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 12.dp).semantics { contentDescription = group },
        horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween),
    ) {
        DURATIONS.forEachIndexed { i, d ->
            ToggleButton(
                d == min, { if (d != min) round(d) },
                Modifier.weight(1f).heightIn(min = 48.dp).semantics { role = Role.RadioButton; selected = d == min },
                shapes = when (i) {
                    0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                    DURATIONS.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                    else -> ButtonGroupDefaults.connectedMiddleButtonShapes()
                },
                contentPadding = PaddingValues(horizontal = 4.dp),
            ) { Text(stringResource(R.string.route_minutes_option, d), style = MaterialTheme.typography.titleMediumEmphasized) }
        }
    }
}

@Composable
internal fun RoundBody(plan: Plan, actions: PlanActions, sunset: Long?) {
    val route = plan.route ?: return
    val count = plan.routes.size
    key(plan.routes) {
        val pager = rememberPagerState(plan.picked) { count }
        val scope = rememberCoroutineScope()
        LaunchedEffect(pager.settledPage) { actions.pick(pager.settledPage) }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            HorizontalPager(pager, contentPadding = PaddingValues(end = if (count > 1) 32.dp else 0.dp), pageSpacing = 8.dp) { Preview(plan.routes[it]) }
            if (count > 1) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilledTonalIconButton(
                        { scope.launch { pager.animateScrollToPage(pager.currentPage - 1) } },
                        enabled = pager.currentPage > 0, shapes = IconButtonDefaults.shapes(),
                    ) { Icon(painterResource(R.drawable.ic_back), stringResource(R.string.route_prev)) }
                    Text(
                        stringResource(R.string.route_suggestion, pager.currentPage + 1, count),
                        Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite },
                        style = MaterialTheme.typography.titleSmall, textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    )
                    FilledTonalIconButton(
                        { scope.launch { pager.animateScrollToPage(pager.currentPage + 1) } },
                        enabled = pager.currentPage < count - 1, shapes = IconButtonDefaults.shapes(),
                    ) { Icon(painterResource(R.drawable.ic_back), stringResource(R.string.route_next), Modifier.graphicsLayer { scaleX = -1f }) }
                }
            }
        }
    }
    FilledTonalButton(actions.otherRounds, Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
        Icon(painterResource(R.drawable.ic_refresh), null, Modifier.size(20.dp))
        Text(stringResource(R.string.route_other_rounds), Modifier.padding(start = 8.dp))
    }
    val now = System.currentTimeMillis() / 1000
    if (sunset != null && sunset >= now && sunset <= now + route.durS) {
        Row(Modifier.semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Icon(painterResource(R.drawable.ic_sun), null, tint = MaterialTheme.colorScheme.tertiary)
            Text(stringResource(R.string.route_sunset, clock(LocalContext.current, sunset * 1000)), style = MaterialTheme.typography.bodyLarge)
        }
    }
    Warnings(route.warn)
    Details(route, round = true)
    actions.describe?.let { DescribeWay(route, it) }
}

/** Ein Vorschlag: Form des Rundwegs neben Dauer und Strecke. */
@Composable
private fun Preview(route: Route) {
    val res = LocalResources.current
    val colors = Sign
    val shape = stringResource(R.string.route_shape)
    Surface(Modifier.fillMaxWidth(), shape = RoundedCornerShape(24.dp), color = MaterialTheme.colorScheme.surfaceContainerHighest) {
        Row(Modifier.padding(16.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(20.dp)) {
            Canvas(Modifier.weight(1f).height(104.dp).semantics { contentDescription = shape }) {
                val inset = 6.dp.toPx()
                val p = fitLine(route.line, size.width - 2 * inset, size.height - 2 * inset).map { (x, y) -> Offset(x + inset, y + inset) }
                if (p.size < 2) return@Canvas
                route.segs.forEachIndexed { n, s ->
                    val end = route.segs.getOrNull(n + 1)?.i ?: p.lastIndex
                    for (i in s.i until end) drawLine(beautyColor(s.beauty, colors), p[i], p[i + 1], 5.dp.toPx(), StrokeCap.Round)
                }
                drawCircle(androidx.compose.ui.graphics.Color.White, 7.dp.toPx(), p[0])
                drawCircle(androidx.compose.ui.graphics.Color.Black, 4.dp.toPx(), p[0])
            }
            Column(Modifier.weight(1f)) {
                BigTime(res.minutes(route.durS))
                Text(res.distance(route.lenM), style = MaterialTheme.typography.titleMedium)
            }
        }
    }
}
