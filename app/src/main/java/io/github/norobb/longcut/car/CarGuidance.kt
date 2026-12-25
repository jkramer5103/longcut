package io.github.norobb.longcut.car

import androidx.car.app.CarContext
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.CarIcon
import androidx.car.app.model.DateTimeWithZone
import androidx.car.app.model.Distance
import androidx.car.app.navigation.model.Destination
import androidx.car.app.navigation.model.Maneuver
import androidx.car.app.navigation.model.MessageInfo
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.navigation.model.RoutingInfo
import androidx.car.app.navigation.model.Step
import androidx.car.app.navigation.model.TravelEstimate
import androidx.car.app.navigation.model.Trip
import androidx.core.graphics.drawable.IconCompat
import io.github.norobb.longcut.R
import io.github.norobb.longcut.core.Turn
import io.github.norobb.longcut.nav.Guide
import io.github.norobb.longcut.nav.GuideState
import io.github.norobb.longcut.nav.instruction
import io.github.norobb.longcut.ui.icon
import java.util.TimeZone
import io.github.norobb.longcut.core.Step as RouteStep

// Übersetzt den Führungszustand des Handys in die Vorlagen des Autos.

internal fun distance(m: Double): Distance = when {
    m < 995 -> Distance.create(Math.round(m.coerceAtLeast(0.0) / 10) * 10.0, Distance.UNIT_METERS)
    else -> Distance.create(m / 1000, Distance.UNIT_KILOMETERS_P1)
}

internal fun estimate(meters: Double, seconds: Double, now: Long = System.currentTimeMillis()): TravelEstimate {
    val s = seconds.coerceAtLeast(0.0).toLong()
    return TravelEstimate.Builder(distance(meters), DateTimeWithZone.create(now + s * 1000, TimeZone.getDefault()))
        .setRemainingTimeSeconds(s).build()
}

internal fun maneuver(ctx: CarContext, step: RouteStep): Maneuver {
    val type = when (step.turn) {
        Turn.DEPART -> Maneuver.TYPE_DEPART
        Turn.SLIGHT_LEFT -> Maneuver.TYPE_TURN_SLIGHT_LEFT
        Turn.LEFT -> Maneuver.TYPE_TURN_NORMAL_LEFT
        Turn.SHARP_LEFT -> Maneuver.TYPE_TURN_SHARP_LEFT
        Turn.SLIGHT_RIGHT -> Maneuver.TYPE_TURN_SLIGHT_RIGHT
        Turn.RIGHT -> Maneuver.TYPE_TURN_NORMAL_RIGHT
        Turn.SHARP_RIGHT -> Maneuver.TYPE_TURN_SHARP_RIGHT
        Turn.U_TURN -> Maneuver.TYPE_U_TURN_LEFT
        // Rechtsverkehr. Die Art mit Ausfahrt verlangt eine Nummer.
        Turn.ROUNDABOUT -> if (step.exit > 0) Maneuver.TYPE_ROUNDABOUT_ENTER_AND_EXIT_CCW else Maneuver.TYPE_ROUNDABOUT_ENTER_CCW
        Turn.FERRY -> Maneuver.TYPE_FERRY_BOAT
        Turn.ARRIVE -> Maneuver.TYPE_DESTINATION
        Turn.STRAIGHT, Turn.RIDE, Turn.PUSH, Turn.STEPS_UP, Turn.STEPS_DOWN -> Maneuver.TYPE_STRAIGHT
    }
    val b = Maneuver.Builder(type).setIcon(CarIcon.Builder(IconCompat.createWithResource(ctx, step.turn.icon)).build())
    if (type == Maneuver.TYPE_ROUNDABOUT_ENTER_AND_EXIT_CCW) b.setRoundaboutExitNumber(step.exit)
    return b.build()
}

private fun carStep(ctx: CarContext, step: RouteStep) =
    Step.Builder(ctx.resources.instruction(step)).setManeuver(maneuver(ctx, step)).build()

/** Null, solange es noch keinen Standort gibt. */
internal fun trip(ctx: CarContext, s: GuideState): Trip? {
    val view = s.view ?: return null
    val step = s.session.route.steps.getOrNull(view.step) ?: return null
    val name = s.session.to?.name?.ifBlank { null } ?: ctx.getString(R.string.kind_round)
    val pace = if (view.leftM > 0) view.leftS / view.leftM else 0.0
    return Trip.Builder()
        .addDestination(Destination.Builder().setName(name).build(), estimate(view.leftM, view.leftS))
        .addStep(carStep(ctx, step), estimate(view.stepDistM, view.stepDistM * pace))
        .build()
}

internal fun guideTemplate(ctx: CarContext, s: GuideState?): NavigationTemplate {
    val view = s?.view
    val step = view?.let { s.session.route.steps.getOrNull(it.step) }
    val message = when {
        view?.offRoute == true && !s.rerouting -> R.string.guide_off_route
        s?.weakGps == true -> R.string.guide_weak_gps
        else -> null
    }
    val info = when {
        message != null -> MessageInfo.Builder(ctx.getString(message)).build()
        step == null || s.rerouting -> RoutingInfo.Builder().setLoading(true).build()
        else -> RoutingInfo.Builder().setCurrentStep(carStep(ctx, step), distance(view.stepDistM)).build()
    }
    val end = Action.Builder().setTitle(ctx.getString(R.string.guide_end)).setOnClickListener { Guide.stop(ctx) }.build()
    val b = NavigationTemplate.Builder().setNavigationInfo(info).setActionStrip(ActionStrip.Builder().addAction(end).build())
    if (view != null) b.setDestinationTravelEstimate(estimate(view.leftM, view.leftS))
    return b.build()
}
