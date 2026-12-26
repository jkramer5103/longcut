package io.github.norobb.longcut.ui.place

import android.graphics.BitmapFactory
import android.text.format.Formatter
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import io.github.norobb.longcut.R
import io.github.norobb.longcut.data.Catalog
import io.github.norobb.longcut.data.Photo
import io.github.norobb.longcut.data.RegionInfo
import io.github.norobb.longcut.data.Review
import io.github.norobb.longcut.data.get
import io.github.norobb.longcut.data.stars
import io.github.norobb.longcut.ui.Sign
import io.github.norobb.longcut.ui.settings.header
import io.github.norobb.longcut.ui.sign.PlainButton
import io.github.norobb.longcut.ui.sign.Waiting
import java.io.IOException
import java.text.NumberFormat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Der Ort liegt außerhalb der geladenen Regionen: was der Katalog dazu sagt. */
data class Outside(val catalog: Catalog = Catalog.IDLE, val offer: RegionInfo? = null)

/** Fotos und Bewertungen; null = lädt noch, `failed` = nicht erreichbar. */
data class Media(val photos: List<Photo>? = null, val reviews: List<Review>? = null, val failed: Boolean = false)

class ExtraActions(
    val look: () -> Unit = {},
    val download: (String) -> Unit = {},
    val otherApp: () -> Unit = {},
    val google: () -> Unit = {},
    val web: (String) -> Unit = {},
)

internal fun LazyListScope.outside(o: Outside, on: ExtraActions) {
    item {
        val wide = Modifier.fillMaxWidth()
        Column(Modifier.padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(stringResource(R.string.place_outside), Modifier.padding(horizontal = 4.dp), style = MaterialTheme.typography.titleMedium)
            val offer = o.offer
            when {
                o.catalog == Catalog.LOADING -> Box(wide.padding(8.dp), Alignment.Center) { Waiting() }
                offer != null -> PlainButton({ on.download(offer.id) }, wide, filled = true) {
                    Text(stringResource(R.string.place_download, offer.label(), Formatter.formatShortFileSize(LocalContext.current, offer.size)))
                }
                o.catalog == Catalog.OK -> Text(stringResource(R.string.place_no_region), Modifier.padding(horizontal = 4.dp))
                else -> {
                    if (o.catalog != Catalog.IDLE) Text(stringResource(R.string.place_region_unknown), Modifier.padding(horizontal = 4.dp))
                    PlainButton(on.look, wide, filled = true) { Text(stringResource(R.string.place_look_region)) }
                }
            }
            PlainButton(on.otherApp, wide) { Text(stringResource(R.string.place_other_app)) }
        }
    }
}

internal fun LazyListScope.photos(media: Media, on: ExtraActions) {
    if (media.photos?.isEmpty() == true) return
    header { stringResource(R.string.place_photos) }
    item {
        val list = media.photos
        if (list == null) Box(Modifier.fillMaxWidth().padding(16.dp), Alignment.Center) { if (!media.failed) Waiting() else Text(stringResource(R.string.place_media_failed)) }
        else LazyRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) { items(list) { Shot(it) { on.web(it.page) } } }
    }
}

@Composable
private fun Shot(p: Photo, open: () -> Unit) {
    val image by produceState<androidx.compose.ui.graphics.ImageBitmap?>(null, p.thumb) {
        value = withContext(Dispatchers.IO) {
            try {
                get(p.thumb, 3 * 1024 * 1024)?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }?.asImageBitmap()
            } catch (_: IOException) {
                null
            }
        }
    }
    val credit = listOf(p.author, p.license).filter { it.isNotEmpty() }.joinToString(", ")
    Column(Modifier.width(260.dp).clickable(role = Role.Button, onClick = open)) {
        val frame = Modifier.width(260.dp).height(180.dp).clip(RoundedCornerShape(10.dp)).background(Sign.sheetHigh)
        image?.let { Image(it, stringResource(R.string.place_photo_desc, p.author), frame, contentScale = ContentScale.Crop) } ?: Box(frame)
        Text(credit, Modifier.padding(horizontal = 4.dp, vertical = 4.dp), style = MaterialTheme.typography.labelSmall, color = Sign.post, maxLines = 2)
    }
}

internal fun LazyListScope.reviews(media: Media?, on: ExtraActions) {
    header { stringResource(R.string.place_reviews) }
    val list = media?.reviews
    if (media != null) item {
        Column(Modifier.padding(horizontal = 4.dp, vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            when {
                list == null -> if (media.failed) Text(stringResource(R.string.place_media_failed)) else Waiting()
                list.isEmpty() -> Text(stringResource(R.string.place_reviews_none), style = MaterialTheme.typography.bodyLarge)
                else -> {
                    stars(list)?.let { Text(rating(it), style = MaterialTheme.typography.headlineSmall) }
                    Text(pluralStringResource(R.plurals.place_review_count, list.size, list.size))
                    list.forEach { r ->
                        Column {
                            r.rating?.let { Text(rating(it / 20.0), style = MaterialTheme.typography.titleMedium) }
                            if (r.text.isNotEmpty()) Text(r.text, style = MaterialTheme.typography.bodyLarge)
                        }
                    }
                    Text(stringResource(R.string.place_reviews_source), style = MaterialTheme.typography.bodySmall, color = Sign.post)
                }
            }
        }
    }
    item { PlainButton(on.google, Modifier.fillMaxWidth()) { Text(stringResource(R.string.place_reviews_google)) } }
}

@Composable
private fun rating(v: Double): String {
    val f = NumberFormat.getNumberInstance(LocalConfiguration.current.locales[0]).apply { maximumFractionDigits = 1 }
    return stringResource(R.string.place_rating, f.format(v))
}
