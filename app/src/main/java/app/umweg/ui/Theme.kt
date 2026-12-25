package app.umweg.ui

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.material3.MotionScheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import app.umweg.R

@OptIn(ExperimentalTextApi::class)
private fun flex(weight: Int, round: Float, width: Float = 100f) = FontFamily(
    Font(
        R.font.google_sans_flex,
        FontWeight(weight),
        variationSettings = FontVariation.Settings(
            FontVariation.weight(weight), FontVariation.width(width), FontVariation.Setting("ROND", round),
        ),
    ),
)

/** Überschriften breit und rund wie ein Wegweiser, Fließtext nüchtern. */
private val Display = flex(620, 100f, 112f)
private val DisplayStrong = flex(800, 100f, 118f)
private val Title = flex(600, 100f)
private val TitleStrong = flex(750, 100f)
private val Body = flex(400, 0f)
private val BodyStrong = flex(600, 0f)

private fun TextStyle.on(f: FontFamily, w: Int) = copy(fontFamily = f, fontWeight = FontWeight(w), letterSpacing = letterSpacing * 0)

private val Type = Typography().run {
    copy(
        displayLarge = displayLarge.on(Display, 620), displayMedium = displayMedium.on(Display, 620), displaySmall = displaySmall.on(Display, 620),
        headlineLarge = headlineLarge.on(Display, 620), headlineMedium = headlineMedium.on(Display, 620), headlineSmall = headlineSmall.on(Display, 620),
        titleLarge = titleLarge.on(Title, 600), titleMedium = titleMedium.on(Title, 600), titleSmall = titleSmall.on(Title, 600),
        bodyLarge = bodyLarge.on(Body, 400), bodyMedium = bodyMedium.on(Body, 400), bodySmall = bodySmall.on(Body, 400),
        labelLarge = labelLarge.on(BodyStrong, 600), labelMedium = labelMedium.on(BodyStrong, 600), labelSmall = labelSmall.on(BodyStrong, 600),
        displayLargeEmphasized = displayLargeEmphasized.on(DisplayStrong, 800), displayMediumEmphasized = displayMediumEmphasized.on(DisplayStrong, 800),
        displaySmallEmphasized = displaySmallEmphasized.on(DisplayStrong, 800), headlineLargeEmphasized = headlineLargeEmphasized.on(DisplayStrong, 800),
        headlineMediumEmphasized = headlineMediumEmphasized.on(DisplayStrong, 800), headlineSmallEmphasized = headlineSmallEmphasized.on(DisplayStrong, 800),
        titleLargeEmphasized = titleLargeEmphasized.on(TitleStrong, 750), titleMediumEmphasized = titleMediumEmphasized.on(TitleStrong, 750),
        titleSmallEmphasized = titleSmallEmphasized.on(TitleStrong, 750), bodyLargeEmphasized = bodyLargeEmphasized.on(BodyStrong, 600),
        bodyMediumEmphasized = bodyMediumEmphasized.on(BodyStrong, 600), labelLargeEmphasized = labelLargeEmphasized.on(BodyStrong, 600),
    )
}

// Rückfall ohne dynamische Farben (Android 10 und 11): Kiefer, Küstenwasser, Ziegel.
private val Light = lightColorScheme(
    primary = Color(0xFF1F6650), onPrimary = Color.White, primaryContainer = Color(0xFFAAF0D3), onPrimaryContainer = Color(0xFF002117),
    secondary = Color(0xFF2C6379), onSecondary = Color.White, secondaryContainer = Color(0xFFC2E8FC), onSecondaryContainer = Color(0xFF001F2A),
    tertiary = Color(0xFFA03D22), onTertiary = Color.White, tertiaryContainer = Color(0xFFFFDBD1), onTertiaryContainer = Color(0xFF3B0900),
    error = Color(0xFFB3261E), onError = Color.White, errorContainer = Color(0xFFF9DEDC), onErrorContainer = Color(0xFF410E0B),
    background = Color(0xFFF4FBF6), onBackground = Color(0xFF161D1A), surface = Color(0xFFF4FBF6), onSurface = Color(0xFF161D1A),
    surfaceVariant = Color(0xFFDBE5DE), onSurfaceVariant = Color(0xFF3F4944), outline = Color(0xFF6F7974), outlineVariant = Color(0xFFBFC9C2),
    surfaceContainerLowest = Color.White, surfaceContainerLow = Color(0xFFEEF5F0), surfaceContainer = Color(0xFFE8F0EA),
    surfaceContainerHigh = Color(0xFFE3EAE5), surfaceContainerHighest = Color(0xFFDDE4DF), inverseSurface = Color(0xFF2B322F),
    inverseOnSurface = Color(0xFFEBF2ED), inversePrimary = Color(0xFF8ED4B8), surfaceDim = Color(0xFFD5DCD7), surfaceBright = Color(0xFFF4FBF6),
)
private val Dark = darkColorScheme(
    primary = Color(0xFF8ED4B8), onPrimary = Color(0xFF00382A), primaryContainer = Color(0xFF00513D), onPrimaryContainer = Color(0xFFAAF0D3),
    secondary = Color(0xFF98CDE6), onSecondary = Color(0xFF003546), secondaryContainer = Color(0xFF0C4B60), onSecondaryContainer = Color(0xFFC2E8FC),
    tertiary = Color(0xFFFFB5A0), onTertiary = Color(0xFF5F1602), tertiaryContainer = Color(0xFF80270E), onTertiaryContainer = Color(0xFFFFDBD1),
    background = Color(0xFF0E1512), onBackground = Color(0xFFDDE4DF), surface = Color(0xFF0E1512), onSurface = Color(0xFFDDE4DF),
    surfaceVariant = Color(0xFF3F4944), onSurfaceVariant = Color(0xFFBFC9C2), outline = Color(0xFF89938D), outlineVariant = Color(0xFF3F4944),
    surfaceContainerLowest = Color(0xFF09100D), surfaceContainerLow = Color(0xFF161D1A), surfaceContainer = Color(0xFF1A211E),
    surfaceContainerHigh = Color(0xFF252B28), surfaceContainerHighest = Color(0xFF303633), inverseSurface = Color(0xFFDDE4DF),
    inverseOnSurface = Color(0xFF2B322F), inversePrimary = Color(0xFF1F6650), surfaceDim = Color(0xFF0E1512), surfaceBright = Color(0xFF343B37),
)

/** Farben der Route auf der Karte. Fest, damit sie sich von Wasser, Wald und jeder dynamischen Farbe abheben. */
data class RouteColors(val low: Color, val mid: Color, val high: Color, val edge: Color, val other: Color)

fun routeColors(dark: Boolean) =
    if (dark) RouteColors(Color(0xFF9E8FA6), Color(0xFFF08A78), Color(0xFFFF5C8A), Color(0xFF0B0F12), Color(0xFF8A9297))
    else RouteColors(Color(0xFF8A7F96), Color(0xFFDD5A55), Color(0xFFC2185B), Color.White, Color(0xFF7C858A))

@Composable
fun UmwegTheme(dark: Boolean = isSystemInDarkTheme(), dynamic: Boolean = true, content: @Composable () -> Unit) {
    val ctx = LocalContext.current
    val scheme: ColorScheme = when {
        dynamic && Build.VERSION.SDK_INT >= 31 -> if (dark) dynamicDarkColorScheme(ctx) else dynamicLightColorScheme(ctx)
        dark -> Dark
        else -> Light
    }
    MaterialExpressiveTheme(colorScheme = scheme, motionScheme = MotionScheme.expressive(), typography = Type, content = content)
}
