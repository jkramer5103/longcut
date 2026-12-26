package io.github.norobb.longcut.ui.settings

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.data.Vehicle
import io.github.norobb.longcut.data.VehicleColour
import io.github.norobb.longcut.map.vehicleBitmap
import io.github.norobb.longcut.map.vehicleColor
import io.github.norobb.longcut.ui.Sign

private val Vehicle.label
    get() = when (this) {
        Vehicle.ARROW -> R.string.vehicle_arrow
        Vehicle.CITY -> R.string.vehicle_city
        Vehicle.ESTATE -> R.string.vehicle_estate
        Vehicle.SPORT -> R.string.vehicle_sport
        Vehicle.VAN -> R.string.vehicle_van
        Vehicle.SNAIL -> R.string.vehicle_snail
    }

private val VehicleColour.label
    get() = when (this) {
        VehicleColour.BLUE -> R.string.colour_blue
        VehicleColour.YELLOW -> R.string.colour_yellow
        VehicleColour.GREEN -> R.string.colour_green
        VehicleColour.RED -> R.string.colour_red
        VehicleColour.DARK -> R.string.colour_black
        VehicleColour.GREY -> R.string.colour_grey
    }

/** Large previews drawn by the function that draws the map image, the colours below. */
@Composable
fun VehiclePicker(vehicle: Vehicle, colour: VehicleColour, pick: (Vehicle) -> Unit, paint: (VehicleColour) -> Unit, modifier: Modifier = Modifier) {
    val c = Sign
    val density = LocalDensity.current.density
    val tile = RoundedCornerShape(12.dp)
    fun Modifier.chosen(on: Boolean) = if (on) border(3.dp, c.ink, tile) else this
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        FlowRow(Modifier.fillMaxWidth().selectableGroup(), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Arrangement.spacedBy(8.dp), maxItemsInEachRow = 3) {
            Vehicle.entries.forEach { v ->
                val name = stringResource(v.label)
                val picture = remember(v, colour, c, density) { vehicleBitmap(density * 1.3f, v, vehicleColor(colour, c), c).asImageBitmap() }
                Box(
                    Modifier.size(96.dp).clip(tile).background(c.sheetHigh).chosen(v == vehicle)
                        .selectable(v == vehicle, role = Role.RadioButton) { pick(v) }.semantics { contentDescription = name },
                    Alignment.Center,
                ) { Image(picture, null) }
            }
        }
        FlowRow(Modifier.fillMaxWidth().selectableGroup(), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Arrangement.spacedBy(8.dp)) {
            VehicleColour.entries.forEach { k ->
                val name = stringResource(k.label)
                Box(
                    Modifier.size(48.dp).clip(tile).chosen(k == colour)
                        .selectable(k == colour, role = Role.RadioButton) { paint(k) }.semantics { contentDescription = name },
                    Alignment.Center,
                ) { Box(Modifier.size(30.dp).clip(CircleShape).background(vehicleColor(k, c)).border(2.dp, c.post, CircleShape)) }
            }
        }
    }
}
