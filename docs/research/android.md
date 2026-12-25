# Android-Stack für Umweg

Abrufdatum aller Quellen: **2026-12-25**. „Quelltext“ = im Sources-Jar/AOSP selbst gelesen, „Build“ = mit einem Wegwerf-Projekt real gebaut, „nicht belegt“ = keine Quelle gefunden.

Kurz-URLs: `GM` = https://dl.google.com/dl/android/maven2 · `DAC` = https://developer.android.com · `AOSP-Conn` = https://android.googlesource.com/platform/packages/modules/Connectivity/+/refs/heads/android17-release · `AOSP-Base` = https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android17-release

## 1. Versionen und Toolchain

### 1.1 Gebaute, funktionierende Kombination

Build (`:app:assembleRelease` mit R8, compileSdk 37, targetSdk 37, minSdk 31, signiertes APK 2,0 MB): **Gradle 9.5.0 + AGP 9.3.3 + Kotlin 2.4.20 + JDK 17**, `compose-bom:2026.09.00` plus **explizit `material3:1.5.0`**, übrige Bibliotheken wie in der Tabelle (außer Benchmark, das nicht im Probe-Projekt war). Mit JDK 21 lief `compileDebugKotlin`.

**Stolperstein:** Das neueste BOM 2026.12.00 (Compose 1.13.1) und auch 2026.11.01 (1.13.0) **bauen mit der lokal installierten Plattform `android-37.0` nicht**. Die AARs `ui`, `foundation`, `foundation-layout` und `animation` tragen `minCompileSdk=37, minCompileMinorSdk=1`, `checkAarMetadata` bricht ab (Build; `aar-metadata.properties` in den AARs, GM). Zwei Wege:

| Weg | Aufwand | Stand |
|---|---|---|
| A: BOM 2026.09.00 (Compose 1.12.1) + `material3:1.5.0` | keiner; material3 1.5.0 verlangt laut POM nur Compose 1.12.0 | gebaut |
| B: `sdkmanager "platforms;android-37.1"` (67,5 MB, stabiler Kanal), dann BOM 2026.12.00 | Download, `compileSdk { version = release(37) { minorApiLevel = 1 } }` (DAC/build); AGP mindestens 9.3.1, also reicht das vorhandene 9.3.3 mit Gradle 9.5.0 | nicht gebaut (Downloadgrenze) |

Quellen: GM/androidx/compose/material3/material3-android/1.5.0/material3-android-1.5.0.pom · https://dl.google.com/android/repository/repository2-3.xml (dort auch 37.2 stabil; 37.2 verlangt AGP 9.4.0 und damit Gradle 9.6.0) · Mindest-AGP je API-Level: DAC/build/releases/about-agp

### 1.2 AGP / Gradle / Kotlin

| AGP | Mindest-Gradle | Bemerkung |
|---|---|---|
| 9.3.x (neueste 9.3.3) | 9.5.0 | passt zum lokalen Gradle; max. API laut Release Notes 37, laut AGP-Tabelle ab 9.3.1 auch 37.1; JDK 17 |
| 9.4.x, 9.5.x (neueste stabile 9.5.3) | 9.6.0 | bräuchte neues Gradle (aktuell 9.9.4) |

- Kotlin-Gradle-Plugin 2.4.20/2.4.21: voll unterstützt Gradle 7.6.3–9.7.0, AGP 8.5.2–9.3.1. AGP 9.3.3 liegt knapp darüber, baut aber (Build). KGP 2.5.0: Gradle 8.14–9.8.1, AGP 8.8.2–9.4.1. https://kotlinlang.org/docs/gradle-configure-project.html
- Kotlin stabil: 2.5.0, daneben 2.4.21. https://repo1.maven.org/maven2/org/jetbrains/kotlin/kotlin-gradle-plugin/maven-metadata.xml
- AGP-Tabelle: DAC/build/releases/about-agp · DAC/build/releases/agp-9-3-0-release-notes · Gradle: https://services.gradle.org/versions/current
- **AGP 9 hat Kotlin eingebaut:** `org.jetbrains.kotlin.android` weglassen. AGP 9.0–9.5 bringt KGP 2.2.10 mit; die gewünschte Version im Root per `buildscript { dependencies { classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.4.20") } }` setzen. `org.jetbrains.kotlin.plugin.compose` und `.serialization` weiter normal anwenden. kapt ist unverträglich, also KSP. DAC/build/migrate-to-built-in-kotlin + Build
- ARM-Server: `-Pandroid.aapt2FromMavenOverride=$HOME/opt/android-sdk/build-tools/37.0.0/aapt2` (so auch in `~/opt/outify-build.sh`). Build

### 1.3 Bibliotheken

Quelle je Zeile: `GM/<gruppe>/<artefakt>/maven-metadata.xml`; minCompileSdk aus dem AAR.

| Artefakt | Stabil | Neuere Vorabversion | minCompileSdk |
|---|---|---|---|
| androidx.compose:compose-bom | 2026.12.00 (→ Weg A: 2026.09.00) | – | – |
| compose ui/foundation/animation | 1.13.1 (Weg A: 1.12.1) | 1.14.0-alpha03 | 37.1 (1.12.1: 37.0) |
| compose.material3:material3 | **1.5.0** (18.11.2026) | 1.6.0-alpha03 | 37.0 |
| material3-adaptive-navigation-suite | 1.5.0 | 1.6.0-alpha03 | – |
| material3.adaptive:adaptive, adaptive-navigation3 | 1.3.0 | 1.4.0-alpha03 | 37.0 |
| activity-compose | 1.13.1 | 1.14.0-alpha03 | 36 |
| navigation3-runtime / -ui | **1.2.2** | 1.3.0-alpha07 | 36 |
| navigation-compose (Nav2) | 2.10.2 | – | 37.0 |
| navigationevent | 1.2.0 | – | – |
| lifecycle-* (inkl. lifecycle-service, lifecycle-viewmodel-navigation3) | 2.11.1 | 2.12.0-rc01 | 37.0 |
| datastore-preferences | 1.3.0 | 1.4.0-alpha01 | 34 |
| room (`androidx.room`) | 2.8.5 | – | – |
| room3 (`androidx.room3`) | 3.0.3 | 3.1.0-rc01 | 34 |
| glance-appwidget, glance-material3 | 1.2.0 | 1.3.0-alpha02 | 35 |
| work-runtime | 2.12.0 | – | 35 |
| core, core-ktx | 1.20.0 (16.12.2026) | – | 37.0 |
| core-splashscreen | 1.2.0 | – | – |
| graphics-shapes | 1.1.0 | – | 34 |
| benchmark-macro-junit4, baselineprofile-Plugin | 1.5.0 | 1.6.0-alpha04 | 34 |
| profileinstaller | 1.4.1 | – | – |
| material-icons-core/-extended | 1.7.8, seit 02/2025 unverändert | – | – |
| kotlinx-coroutines-android / kotlinx-serialization-json | 1.11.0 / 1.13.0 | 1.12.0-rc01 / – | – |
| KSP | 2.3.16 | – | – |

Höchster `minSdk` dieser Artefakte ist 24.

- **Room 3** ist ein eigenes Paket: KMP, Coroutinen-only, nur Kotlin-Codegen, **KSP Pflicht**, kein SupportSQLite (außer über den Übergangs-Wrapper `room3-sqlite-wrapper`). Dazu FTS5 per `@Fts5`. DAC/jetpack/androidx/releases/room3
- **Navigation 3** ist stabil und reicht hier (Build):

```kotlin
@Serializable data object Home : NavKey
@Serializable data class Tour(val id: Long) : NavKey
val bs = rememberNavBackStack(Home)                      // NavBackStack<NavKey>
NavDisplay(
    backStack = bs, onBack = { bs.removeLastOrNull() },
    entryDecorators = listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()),
    entryProvider = entryProvider { entry<Home> { /* bs.add(Tour(1)) */ }; entry<Tour> { key -> /* key.id */ } },
)
// weitere Parameter: sceneStrategies, sceneDecoratorStrategies, sharedTransitionScope, sizeTransform,
// transitionSpec, popTransitionSpec, predictivePopTransitionSpec
```

Zweispaltig auf großen Displays: `rememberListDetailSceneStrategy()` aus adaptive-navigation3 (`@ExperimentalMaterial3AdaptiveApi`) in `sceneStrategies`; Einträge mit `metadata = ListDetailSceneStrategy.listPane()/detailPane()` (Quelltext).

## 2. Material 3 Expressive in material3 1.5.0

Quelle: GM/androidx/compose/material3/material3-android/1.5.0/material3-android-1.5.0-sources.jar (Quelltext), Release Notes: DAC/jetpack/androidx/releases/compose-material3

### 2.1 Status

| API | Status in 1.5.0 |
|---|---|
| MaterialExpressiveTheme, MotionScheme.standard/expressive, expressiveLightColorScheme | stabil |
| Typography `*Emphasized`, Shapes `largeIncreased/extraLargeIncreased/extraExtraLarge` | stabil |
| ButtonGroup, Connected ButtonGroup (Shapes in ButtonGroupDefaults) | stabil |
| ToggleButton, Elevated-/FilledTonal-/OutlinedToggleButton | stabil |
| SplitButtonLayout + SplitButtonDefaults | stabil |
| Button/IconButton mit `shapes` (Morph beim Drücken), Größen XS–XL | stabil |
| Horizontal-/VerticalFloatingToolbar (mit und ohne FAB) | stabil |
| FloatingActionButtonMenu, ToggleFloatingActionButton, Medium-/Small-/LargeExtended-FAB | stabil |
| Linear-/CircularWavyProgressIndicator | stabil |
| WideNavigationRail, ModalWideNavigationRail, ShortNavigationBar | stabil |
| ListItem (interaktiv), SegmentedListItem | stabil |
| Slider/VerticalSlider/RangeSlider mit State, CenteredTrack | stabil |
| SearchBar mit SearchBarState, ExpandedFullScreen*/ExpandedDocked* | stabil |
| DropdownMenuPopup/-Group, Selectable-/CheckableDropdownMenuItem | stabil |
| TopAppBar mit subtitle, Medium-/LargeFlexibleTopAppBar, FlexibleBottomAppBar | stabil |
| PullToRefreshBox | stabil |
| **LoadingIndicator, ContainedLoadingIndicator, LoadingIndicatorDefaults, PullToRefreshDefaults.LoadingIndicator** | `@ExperimentalMaterial3ExpressiveApi` |
| **MaterialShapes, `RoundedPolygon.toShape/toPath`, `Morph.toPath`** | `@ExperimentalMaterial3ExpressiveApi` |
| **BottomSheet, ModalBottomSheet, BottomSheetScaffold, SheetState, rememberBottomSheetState** | `@ExperimentalMaterial3Api` |
| **AppBarWithSearch, Tooltips, Carousel-Parallax, ComposeMaterial3Flags** | `@ExperimentalMaterial3Api` |

Es braucht also nur zwei Opt-ins, projektweit: `kotlin { compilerOptions { optIn.addAll("androidx.compose.material3.ExperimentalMaterial3Api", "androidx.compose.material3.ExperimentalMaterial3ExpressiveApi") } }`.

### 2.2 Fallen (alle am Quelltext geprüft)

1. **`Typography()` liefert in 1.5.0 keine echten Emphasized-Stile.** Der parameterlose Aufruf landet im 15-Parameter-Konstruktor, der `displayLargeEmphasized = displayLarge` usw. setzt (Bytecode des Probe-Builds bestätigt das). Das gilt auch für den Standardwert in `MaterialExpressiveTheme`. Abhilfe: **`Typography(fontFamily = FontFamily.Default)`** (oder eigene Schrift). Dieser Konstruktor füllt die Emphasized-Stile aus den Tokens. Google ändert das Verhalten erst in 1.6.0-alpha03.
2. **`MaterialExpressiveTheme` ohne `colorScheme` ist immer hell** (`expressiveLightColorScheme()`). Eine expressive Dunkelvariante gibt es nicht: `darkColorScheme()` oder `dynamicDarkColorScheme(context)` übergeben.
3. **Slider: `onValueChange` muss den State selbst setzen:** `Slider(state = s, onValueChange = { s.value = it })`. `onValueChange` ist in der öffentlichen Fassung Pflicht (die mit `null`-Standard ist nur noch `HIDDEN` für Binärkompatibilität); die Komponente schreibt den Wert nicht selbst. Das Beispiel in den Release Notes („optional side effects“) ist irreführend.
4. **Namen in den Release Notes stimmen teils nicht.** Im Jar heißen sie `SplitButtonLayout` (kein `SplitButton`), `LinearWavyProgressIndicator`, `CircularWavyProgressIndicator`.
5. **ButtonGroup ist ein DSL, kein Row-Slot:** `clickableItem`, `toggleableItem`, `customItem`. `overflowIndicator` ist Pflicht. In `customItem` braucht `Modifier.animateWidth(interactionSource)` dieselbe `MutableInteractionSource` wie der Button.
6. **Connected ButtonGroup ist keine eigene Komponente**, sondern `Row(Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween))` mit `ToggleButton` und `connectedLeading/Middle/TrailingButtonShapes()`.
7. **Sheets:** `rememberModalBottomSheetState` ist deprecated, stattdessen `rememberBottomSheetState(initialValue, enabledValues)`. `PartiallyExpanded` wird nicht mehr automatisch entfernt; wer es nicht will, lässt es in `enabledValues` weg.
8. **ListItem:** Die Fassung mit `headlineContent` ist deprecated; der Titel ist jetzt das letzte Lambda.
9. `ButtonGroupMenuState` übersteht in 1.5.0 keine Konfigurationsänderung (behoben in 1.6.0-alpha02).

### 2.3 Geprüftes Muster (Build)

```kotlin
MaterialExpressiveTheme(
    colorScheme = if (dark) darkColorScheme() else expressiveLightColorScheme(),
    motionScheme = MotionScheme.expressive(),
    typography = Typography(fontFamily = FontFamily.Default),   // siehe Falle 1
) { … }

Row(horizontalArrangement = Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween)) {
    modi.forEachIndexed { i, m ->
        ToggleButton(checked = sel == i, onCheckedChange = { sel = i }, modifier = Modifier.weight(1f),
            buttonSize = ToggleButtonSize.Medium,
            shapes = when (i) { 0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                modi.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                else -> ButtonGroupDefaults.connectedMiddleButtonShapes() }) { Text(m) }
    }
}
ButtonGroup(overflowIndicator = { ButtonGroupDefaults.OverflowIndicator(it) }) {
    clickableItem(onClick = {}, label = "A", weight = 1f)
    toggleableItem(checked = true, label = "B", onCheckedChange = {})
}
SplitButtonLayout(
    leadingButton = { SplitButtonDefaults.LeadingButton(onClick = {}) { Text("Los") } },
    trailingButton = { SplitButtonDefaults.TrailingButton(checked = open, onCheckedChange = { open = it }) { Icon(…) } })
HorizontalFloatingToolbar(expanded = true, colors = FloatingToolbarDefaults.vibrantFloatingToolbarColors(),
    floatingActionButton = { FloatingToolbarDefaults.VibrantFloatingActionButton(onClick = {}) { Icon(…) } }) { … }
FloatingActionButtonMenu(expanded = open,
    button = { ToggleFloatingActionButton(checked = open, onCheckedChange = { open = it }) { /* checkedProgress: Float */ } }) {
    FloatingActionButtonMenuItem(onClick = {}, text = { Text("…") }, icon = { … }) }
Column(verticalArrangement = Arrangement.spacedBy(ListItemDefaults.SegmentedGap)) {
    SegmentedListItem(onClick = {}, shapes = ListItemDefaults.segmentedShapes(index = 0, count = n)) { Text("Titel") } }
val s = rememberSliderState(.5f, trackRange = 0f..1f)
Slider(state = s, onValueChange = { s.value = it }, track = { SliderDefaults.CenteredTrack(it) })
val sb = rememberSearchBarState(); val tf = rememberTextFieldState()
val input = @Composable { SearchBarDefaults.InputField(textFieldState = tf, searchBarState = sb, onSearch = {}) }
SearchBar(state = sb, inputField = input)
ExpandedFullScreenContainedSearchBar(state = sb, inputField = input) { /* Treffer */ }
BottomSheetScaffold(sheetContent = { … }, sheetPeekHeight = 128.dp,
    scaffoldState = rememberBottomSheetScaffoldState(rememberBottomSheetState(
        initialValue = SheetValue.PartiallyExpanded, enabledValues = setOf(SheetValue.PartiallyExpanded, SheetValue.Expanded)))) { pad -> }
ContainedLoadingIndicator(progress = { .3f }, containerShape = MaterialShapes.Cookie9Sided.toShape())
```

### 2.4 Signaturen

Automatisch aus dem Sources-Jar gezogen. Kürzel: `@C` = `@Composable`; `@C ()` = `@Composable () -> Unit`; `modifier` = `modifier: Modifier = Modifier`; `interactionSource?` = `interactionSource: MutableInteractionSource? = null`; `(…Color = Unspecified)` = je Farbrolle ein optionaler Color-Parameter; `[EXPR]`/`[M3API]` = experimentell; `vals:` = Default-Konstanten. Standardwerte mit `…Tokens` sind intern und nur zur Orientierung. Weggelassen: deprecated/versteckte Überladungen, `*Colors`-/`*Elevation`-Klassen, reine Farb-Properties und gleich gebaute Varianten:

- `ElevatedToggleButton`, `FilledTonalToggleButton`, `OutlinedToggleButton`: Parameter wie `ToggleButton`, Defaults aus `<Name>Defaults`.
- `SplitButtonDefaults.Tonal|Outlined|Elevated` + `LeadingButton` / `TrailingButton(checked, …)`: Parameter wie `LeadingButton`/`TrailingButton`; ein TrailingButton mit `onClick` existiert nur gefüllt.
- `ElevatedButton`, `FilledTonalButton`, `OutlinedButton`, `TextButton` und `Filled|FilledTonal|Outlined` + `IconButton`/`IconToggleButton`: wie `Button`/`IconButton`; Outlined-IconButtons zusätzlich mit `border`.
- `IconButtonDefaults`: `shapes(shape?, pressedShape?)`, `toggleableShapes(shape?, pressedShape?, checkedShape?)`, `extraSmall|small|medium|large|extraLargeContainerSize(widthOption = IconButtonWidthOption.Uniform)`.
- `Small|Medium|LargeExtendedFloatingActionButton`: wie `ExtendedFloatingActionButton`.
- `Typography(...)`/`copy(...)`: 15 Stile plus 15 mit Suffix `Emphasized`, z. B. `titleLargeEmphasized`.
- `Shapes(extraSmall, small, medium, large, extraLarge, largeIncreased, extraLargeIncreased, extraExtraLarge)`, alle `CornerBasedShape` mit Default aus `ShapeDefaults`.
- Enums: `SheetValue { Hidden, Expanded, PartiallyExpanded }`, `SearchBarValue { Collapsed, Expanded }`, `WideNavigationRailValue { Collapsed, Expanded }`, `NavigationItemIconPosition.Top|Start`.
- Expressive Federn (Dämpfung/Steifigkeit): spatial default 0.8/380, fast 0.6/800, slow 0.8/200; effects default 1.0/1600, fast 1.0/3800, slow 1.0/800.

#### MaterialShapes (experimentell)

```kotlin
[EXPR] fun Morph.toPath(progress: Float, path: Path = Path(), startAngle: Int = 0): Path
[EXPR] fun RoundedPolygon.toPath(startAngle: Int = 0): Path
[EXPR] @C fun RoundedPolygon.toShape(startAngle: Int = 0): Shape
// MaterialShapes.<Name>: RoundedPolygon – Morph(a, b) aus androidx.graphics.shapes
Circle Square Slanted Arch Fan Arrow SemiCircle Oval Pill Triangle Diamond ClamShell Pentagon Gem Sunny VerySunny
Cookie4Sided Cookie6Sided Cookie7Sided Cookie9Sided Cookie12Sided Ghostish Clover4Leaf Clover8Leaf Burst SoftBurst
Boom SoftBoom Flower Puffy PuffyDiamond PixelCircle PixelTriangle Bun Heart
```

#### Theme und Motion

```kotlin
@C fun MaterialTheme(colorScheme: ColorScheme = MaterialTheme.colorScheme, shapes: Shapes = MaterialTheme.shapes, typography: Typography = MaterialTheme.typography, content: @C ()): Unit
@C fun MaterialTheme(colorScheme: ColorScheme = MaterialTheme.colorScheme, motionScheme: MotionScheme = MaterialTheme.motionScheme, shapes: Shapes = MaterialTheme.shapes, typography: Typography = MaterialTheme.typography, content: @C ())
object MaterialTheme
    val colorScheme: ColorScheme
    @C val typography: Typography
    @C val shapes: Shapes
    @C val motionScheme: MotionScheme
    @C val LocalMaterialTheme: CompositionLocal<Values>
    class Values(val colorScheme: ColorScheme = lightColorScheme(), val typography: Typography = Typography(), val shapes: Shapes = Shapes(), val motionScheme: MotionScheme = standard())
@C fun MaterialExpressiveTheme(colorScheme: ColorScheme? = null, motionScheme: MotionScheme? = null, shapes: Shapes? = null, typography: Typography? = null, content: @C ())
interface MotionScheme
    fun <T> defaultSpatialSpec(): FiniteAnimationSpec<T>
    fun <T> fastSpatialSpec(): FiniteAnimationSpec<T>
    fun <T> slowSpatialSpec(): FiniteAnimationSpec<T>
    fun <T> defaultEffectsSpec(): FiniteAnimationSpec<T>
    fun <T> fastEffectsSpec(): FiniteAnimationSpec<T>
    fun <T> slowEffectsSpec(): FiniteAnimationSpec<T>
    companion object
        @Suppress("UNCHECKED_CAST") fun standard(): MotionScheme
        fun expressive(): MotionScheme
```

#### ButtonGroup / Connected ButtonGroup

```kotlin
@C fun ButtonGroup(overflowIndicator: @C (ButtonGroupMenuState) -> Unit, modifier, expandedRatio: Float = ButtonGroupDefaults.ExpandedRatio, horizontalArrangement: Arrangement.Horizontal = ButtonGroupDefaults.HorizontalArrangement, verticalAlignment: Alignment.Vertical = Alignment.Top, content: ButtonGroupScope.() -> Unit)
object ButtonGroupDefaults
    val ExpandedRatio: Float = 0.15f
    val HorizontalArrangement: Arrangement.Horizontal
    vals: ConnectedSpaceBetween: Dp, connectedLeadingButtonShape: Shape, connectedLeadingButtonPressShape: Shape, connectedTrailingButtonShape: Shape, connectedTrailingButtonPressShape: Shape
    val connectedButtonCheckedShape: RoundedCornerShape = ShapeTokens.CornerFull
    vals: connectedMiddleButtonPressShape: Shape
    @C fun connectedLeadingButtonShapes(shape: Shape = connectedLeadingButtonShape, pressedShape: Shape = connectedLeadingButtonPressShape, checkedShape: Shape = connectedButtonCheckedShape): ToggleButtonShapes
    @C fun connectedMiddleButtonShapes(shape: Shape = ShapeDefaults.Small, pressedShape: Shape = connectedMiddleButtonPressShape, checkedShape: Shape = connectedButtonCheckedShape): ToggleButtonShapes
    @C fun connectedTrailingButtonShapes(shape: Shape = connectedTrailingButtonShape, pressedShape: Shape = connectedTrailingButtonPressShape, checkedShape: Shape = connectedButtonCheckedShape): ToggleButtonShapes
    @C fun OverflowIndicator(menuState: ButtonGroupMenuState, modifier, enabled: Boolean = true, shape: Shape = IconButtonDefaults.filledShape, colors: IconButtonColors = IconButtonDefaults.filledIconButtonColors(), interactionSource?)
class ButtonGroupMenuState(initialIsShowing: Boolean = false)
    var isShowing: Boolean by mutableStateOf(initialIsShowing)
    fun dismiss(): Unit
    fun show(): Unit
sealed interface ButtonGroupScope
    fun Modifier.weight(weight: Float ): Modifier
    fun Modifier.animateWidth(interactionSource: InteractionSource): Modifier
    fun Modifier.animateWidth(interactionSource: InteractionSource, compressionLimit: Dp): Modifier
    fun Modifier.align(alignment: Alignment.Vertical): Modifier
    fun clickableItem(onClick: () -> Unit, label: String, icon: (@C ())? = null, weight: Float = Float.NaN, enabled: Boolean = true): Unit
    fun toggleableItem(checked: Boolean, label: String, onCheckedChange: (Boolean) -> Unit, icon: (@C ())? = null, weight: Float = Float.NaN, enabled: Boolean = true): Unit
    fun customItem(buttonGroupContent: @C (), menuContent: @C (ButtonGroupMenuState) -> Unit): Unit
```

#### ToggleButton

```kotlin
@C fun ToggleButton(checked: Boolean, onCheckedChange: (Boolean) -> Unit, modifier, buttonSize: ToggleButtonSize = ToggleButtonDefaults.size, enabled: Boolean = true, icon: @C (() -> Unit)? = null, shapes: ToggleButtonShapes = ToggleButtonDefaults.shapesFor(buttonSize), colors: ToggleButtonColors = ToggleButtonDefaults.colors(), elevation: ToggleButtonElevation? = ToggleButtonDefaults.elevation(), border: BorderStroke? = null, contentPadding: PaddingValues = ToggleButtonDefaults.contentPaddingFor(buttonSize, hasStartIcon = icon != null), interactionSource?, content: @C RowScope.() -> Unit)
value class ToggleButtonSize internal constructor(val height: Dp)
    companion object
    vals: ExtraSmall: ToggleButtonSize, Small: ToggleButtonSize, Medium: ToggleButtonSize, Large: ToggleButtonSize, ExtraLarge: ToggleButtonSize
object ToggleButtonDefaults
    vals: size: ToggleButtonSize, MinHeight: Dp, IconSpacing: Dp, IconSize: Dp
    fun contentPaddingFor(buttonHeight: Dp, hasStartIcon: Boolean = false, hasEndIcon: Boolean = false): PaddingValues
    fun contentPaddingFor(buttonSize: ToggleButtonSize, hasStartIcon: Boolean = false, hasEndIcon: Boolean = false): PaddingValues
    vals: shape: Shape, pressedShape: Shape, checkedShape: Shape
    @C fun colors(): ToggleButtonColors
    @C fun colors(…Color = Unspecified): ToggleButtonColors
    @C fun shapesFor(buttonHeight: Dp): ToggleButtonShapes
    @C fun shapesFor(buttonSize: ToggleButtonSize): ToggleButtonShapes
class ToggleButtonShapes(val shape: Shape, val pressedShape: Shape, val checkedShape: Shape)
```

#### SplitButton

```kotlin
@C fun SplitButtonLayout(leadingButton: @C (), trailingButton: @C (), modifier, spacing: Dp = SplitButtonDefaults.Spacing)
object SplitButtonDefaults
    vals: LeadingIconSize: Dp, TrailingIconSize: Dp, Spacing: Dp, ExtraSmallInnerCornerSize: CornerSize, SmallInnerCornerSize: CornerSize, MediumInnerCornerSize: CornerSize, LargeInnerCornerSize: CornerSize, ExtraLargeInnerCornerSize: CornerSize, ExtraSmallInnerCornerSizePressed: CornerSize, SmallInnerCornerSizePressed: CornerSize, MediumInnerCornerSizePressed: CornerSize, LargeInnerCornerSizePressed: CornerSize, ExtraLargeInnerCornerSizePressed: CornerSize, OuterCornerSize: CornerSize, ExtraSmallLeadingButtonContentPadding: PaddingValues, SmallLeadingButtonContentPadding: PaddingValues, MediumLeadingButtonContentPadding: PaddingValues, LargeLeadingButtonContentPadding: PaddingValues, ExtraLargeLeadingButtonContentPadding: PaddingValues, ExtraSmallTrailingButtonContentPadding: PaddingValues, SmallTrailingButtonContentPadding: PaddingValues, MediumTrailingButtonContentPadding: PaddingValues, LargeTrailingButtonContentPadding: PaddingValues, ExtraLargeTrailingButtonContentPadding: PaddingValues, ExtraSmallTrailingButtonIconSize: Dp, SmallTrailingButtonIconSize: Dp, MediumTrailingButtonIconSize: Dp, LargeTrailingButtonIconSize: Dp, ExtraLargeTrailingButtonIconSize: Dp, SmallContainerHeight: Dp, ExtraSmallContainerHeight: Dp, MediumContainerHeight: Dp, LargeContainerHeight: Dp, ExtraLargeContainerHeight: Dp
    @C fun leadingButtonShapesFor(buttonHeight: Dp): SplitButtonShapes
    @C fun trailingButtonShapesFor(buttonHeight: Dp): SplitButtonShapes
    fun leadingButtonContentPaddingFor(buttonHeight: Dp): PaddingValues
    fun trailingButtonContentPaddingFor(buttonHeight: Dp): PaddingValues
    fun leadingButtonIconSizeFor(buttonHeight: Dp): Dp
    fun trailingButtonIconSizeFor(buttonHeight: Dp): Dp
    @C fun LeadingButton(onClick: () -> Unit, modifier, enabled: Boolean = true, shapes: SplitButtonShapes = leadingButtonShapesFor(SmallContainerHeight), colors: ButtonColors = ButtonDefaults.buttonColors(), elevation: ButtonElevation? = ButtonDefaults.buttonElevation(), border: BorderStroke? = null, contentPadding: PaddingValues = leadingButtonContentPaddingFor(SmallContainerHeight), interactionSource?, content: @C RowScope.() -> Unit)
    @C fun TrailingButton(onClick: () -> Unit, modifier, enabled: Boolean = true, shapes: SplitButtonShapes = trailingButtonShapesFor(SmallContainerHeight), colors: ButtonColors = ButtonDefaults.buttonColors(), elevation: ButtonElevation? = ButtonDefaults.buttonElevation(), border: BorderStroke? = null, contentPadding: PaddingValues = trailingButtonContentPaddingFor(SmallContainerHeight), interactionSource?, content: @C RowScope.() -> Unit)
    @C fun TrailingButton(checked: Boolean, onCheckedChange: (Boolean) -> Unit, modifier, enabled: Boolean = true, shapes: SplitButtonShapes = trailingButtonShapesFor(SmallContainerHeight), colors: ButtonColors = ButtonDefaults.buttonColors(), elevation: ButtonElevation? = ButtonDefaults.buttonElevation(), border: BorderStroke? = null, contentPadding: PaddingValues = trailingButtonContentPaddingFor(SmallContainerHeight), interactionSource?, content: @C RowScope.() -> Unit)
class SplitButtonShapes(val shape: Shape, val pressedShape: Shape?, val checkedShape: Shape?)
```

#### Buttons und IconButtons mit Shape-Morph

```kotlin
@C fun Button(onClick: () -> Unit, modifier, enabled: Boolean = true, shape: Shape = ButtonDefaults.shape, colors: ButtonColors = ButtonDefaults.buttonColors(), elevation: ButtonElevation? = ButtonDefaults.buttonElevation(), border: BorderStroke? = null, contentPadding: PaddingValues = ButtonDefaults.ContentPadding, interactionSource?, content: @C RowScope.() -> Unit)
@C fun Button(onClick: () -> Unit, shapes: ButtonShapes, modifier, enabled: Boolean = true, colors: ButtonColors = ButtonDefaults.buttonColors(), elevation: ButtonElevation? = ButtonDefaults.buttonElevation(), border: BorderStroke? = null, contentPadding: PaddingValues = ButtonDefaults.contentPaddingFor(ButtonDefaults.MinHeight), interactionSource?, content: @C RowScope.() -> Unit)
object ButtonDefaults
    vals: ContentPadding: PaddingValues, ButtonWithIconContentPadding: PaddingValues, SmallContentPadding: PaddingValues, ExtraSmallContentPadding: PaddingValues, MediumContentPadding: PaddingValues, LargeContentPadding: PaddingValues, ExtraLargeContentPadding: PaddingValues, TextButtonContentPadding: PaddingValues, TextButtonWithIconContentPadding: PaddingValues, MinWidth: Dp, MinHeight: Dp, ExtraSmallContainerHeight: Dp, MediumContainerHeight: Dp, LargeContainerHeight: Dp, ExtraLargeContainerHeight: Dp, IconSize: Dp, ExtraSmallIconSize: Dp, SmallIconSize: Dp, MediumIconSize: Dp, LargeIconSize: Dp, ExtraLargeIconSize: Dp, IconSpacing: Dp, ExtraSmallIconSpacing: Dp, MediumIconSpacing: Dp, LargeIconSpacing: Dp, ExtraLargeIconSpacing: Dp, squareShape: Shape, pressedShape: Shape, extraSmallPressedShape: Shape, mediumPressedShape: Shape, largePressedShape: Shape, extraLargePressedShape: Shape, shape: Shape, elevatedShape: Shape, filledTonalShape: Shape, outlinedShape: Shape, textShape: Shape
    @C fun shapes(): ButtonShapes
    @C fun shapes(shape: Shape? = null, pressedShape: Shape? = null): ButtonShapes
    @C fun buttonColors(): ButtonColors
    @C fun buttonColors(…Color = Unspecified): ButtonColors
    @C fun elevatedButtonColors(): ButtonColors
    @C fun elevatedButtonColors(…Color = Unspecified): ButtonColors
    @C fun filledTonalButtonColors(): ButtonColors
    @C fun filledTonalButtonColors(…Color = Unspecified): ButtonColors
    @C fun outlinedButtonColors(): ButtonColors
    @C fun outlinedButtonColors(…Color = Unspecified): ButtonColors
    @C fun textButtonColors(): ButtonColors
    @C fun textButtonColors(…Color = Unspecified): ButtonColors
    val outlinedButtonBorder: BorderStroke
    @C fun outlinedButtonBorder(enabled: Boolean = true): BorderStroke
    @C fun shapesFor(buttonHeight: Dp): ButtonShapes
    fun contentPaddingFor(buttonHeight: Dp, hasStartIcon: Boolean = false, hasEndIcon: Boolean = false): PaddingValues
    fun iconSizeFor(buttonHeight: Dp): Dp
    fun iconSpacingFor(buttonHeight: Dp): Dp
    @C fun textStyleFor(buttonHeight: Dp): TextStyle
class ButtonShapes(val shape: Shape, val pressedShape: Shape)
@C fun IconButton(onClick: () -> Unit, modifier, enabled: Boolean = true, colors: IconButtonColors = IconButtonDefaults.iconButtonColors(), interactionSource?, shape: Shape = IconButtonDefaults.standardShape, content: @C ()): Unit
@C fun IconButton(onClick: () -> Unit, shapes: IconButtonShapes, modifier, enabled: Boolean = true, colors: IconButtonColors = IconButtonDefaults.iconButtonColors(), interactionSource?, content: @C ())
@C fun IconToggleButton(checked: Boolean, onCheckedChange: (Boolean) -> Unit, modifier, enabled: Boolean = true, colors: IconToggleButtonColors = IconButtonDefaults.iconToggleButtonColors(), interactionSource?, shape: Shape = IconButtonDefaults.standardShape, content: @C ()): Unit
@C fun IconToggleButton(checked: Boolean, onCheckedChange: (Boolean) -> Unit, shapes: IconToggleButtonShapes, modifier, enabled: Boolean = true, colors: IconToggleButtonColors = IconButtonDefaults.iconToggleButtonVibrantColors(), interactionSource?, content: @C ())
class IconButtonShapes(val shape: Shape, val pressedShape: Shape = shape)
class IconToggleButtonShapes(val shape: Shape, val pressedShape: Shape = shape, val checkedShape: Shape = shape)
```

#### FloatingToolbar

```kotlin
@C fun HorizontalFloatingToolbar(expanded: Boolean, modifier, colors: FloatingToolbarColors = FloatingToolbarDefaults.standardFloatingToolbarColors(), contentPadding: PaddingValues = FloatingToolbarDefaults.ContentPadding, scrollBehavior: FloatingToolbarScrollBehavior? = null, shape: Shape = FloatingToolbarDefaults.ContainerShape, leadingContent: @C (RowScope.() -> Unit)? = null, trailingContent: @C (RowScope.() -> Unit)? = null, expandedShadowElevation: Dp = FloatingToolbarDefaults.ContainerExpandedElevation, collapsedShadowElevation: Dp = FloatingToolbarDefaults.ContainerCollapsedElevation, content: @C RowScope.() -> Unit)
@C fun HorizontalFloatingToolbar(expanded: Boolean, floatingActionButton: @C (), modifier, colors: FloatingToolbarColors = FloatingToolbarDefaults.standardFloatingToolbarColors(), contentPadding: PaddingValues = FloatingToolbarDefaults.ContentPadding, scrollBehavior: FloatingToolbarScrollBehavior? = null, shape: Shape = FloatingToolbarDefaults.ContainerShape, floatingActionButtonPosition: FloatingToolbarHorizontalFabPosition = FloatingToolbarHorizontalFabPosition.End, animationSpec: FiniteAnimationSpec<Float> = FloatingToolbarDefaults.animationSpec(), expandedShadowElevation: Dp = FloatingToolbarDefaults.ContainerExpandedElevationWithFab, collapsedShadowElevation: Dp = FloatingToolbarDefaults.ContainerCollapsedElevationWithFab, content: @C RowScope.() -> Unit)
@C fun VerticalFloatingToolbar(expanded: Boolean, modifier, colors: FloatingToolbarColors = FloatingToolbarDefaults.standardFloatingToolbarColors(), contentPadding: PaddingValues = FloatingToolbarDefaults.ContentPadding, scrollBehavior: FloatingToolbarScrollBehavior? = null, shape: Shape = FloatingToolbarDefaults.ContainerShape, leadingContent: @C (ColumnScope.() -> Unit)? = null, trailingContent: @C (ColumnScope.() -> Unit)? = null, expandedShadowElevation: Dp = FloatingToolbarDefaults.ContainerExpandedElevation, collapsedShadowElevation: Dp = FloatingToolbarDefaults.ContainerCollapsedElevation, content: @C ColumnScope.() -> Unit)
@C fun VerticalFloatingToolbar(expanded: Boolean, floatingActionButton: @C (), modifier, colors: FloatingToolbarColors = FloatingToolbarDefaults.standardFloatingToolbarColors(), contentPadding: PaddingValues = FloatingToolbarDefaults.ContentPadding, scrollBehavior: FloatingToolbarScrollBehavior? = null, shape: Shape = FloatingToolbarDefaults.ContainerShape, floatingActionButtonPosition: FloatingToolbarVerticalFabPosition = FloatingToolbarVerticalFabPosition.Bottom, animationSpec: FiniteAnimationSpec<Float> = FloatingToolbarDefaults.animationSpec(), expandedShadowElevation: Dp = FloatingToolbarDefaults.ContainerExpandedElevationWithFab, collapsedShadowElevation: Dp = FloatingToolbarDefaults.ContainerCollapsedElevationWithFab, content: @C ColumnScope.() -> Unit)
sealed interface FloatingToolbarScrollBehavior : NestedScrollConnection
    val exitDirection: FloatingToolbarExitDirection
    val state: FloatingToolbarState
    val snapAnimationSpec: AnimationSpec<Float>
    val flingAnimationSpec: DecayAnimationSpec<Float>
    val floatingScrollBehaviorModifier: Modifier
object FloatingToolbarDefaults
    vals: ContainerSize: Dp, ContainerExpandedElevation: Dp, ContainerCollapsedElevation: Dp, ContainerExpandedElevationWithFab: Dp, ContainerCollapsedElevationWithFab: Dp, ContainerShape: Shape, ContentPadding: PaddingValues, ScreenOffset: Dp
    @C fun <T> animationSpec(): FiniteAnimationSpec<T>
    @C fun exitAlwaysScrollBehavior(exitDirection: FloatingToolbarExitDirection, state: FloatingToolbarState = rememberFloatingToolbarState(), snapAnimationSpec: AnimationSpec<Float> = MotionSchemeKeyTokens.DefaultEffects.value(), flingAnimationSpec: DecayAnimationSpec<Float> = rememberSplineBasedDecay()): FloatingToolbarScrollBehavior
    @C fun horizontalEnterTransition(expandFrom: Alignment.Horizontal): EnterTransition
    @C fun verticalEnterTransition(expandFrom: Alignment.Vertical): EnterTransition
    @C fun horizontalExitTransition(shrinkTowards: Alignment.Horizontal): ExitTransition
    @C fun verticalExitTransition(shrinkTowards: Alignment.Vertical): ExitTransition
    @C fun standardFloatingToolbarColors(): FloatingToolbarColors
    @C fun vibrantFloatingToolbarColors(): FloatingToolbarColors
    @C fun standardFloatingToolbarColors(…Color = Unspecified): FloatingToolbarColors
    @C fun vibrantFloatingToolbarColors(…Color = Unspecified): FloatingToolbarColors
    @C fun VibrantFloatingActionButton(onClick: () -> Unit, modifier, shape: Shape = FloatingActionButtonDefaults.shape, containerColor: Color = vibrantFloatingToolbarColors().fabContainerColor, contentColor: Color = vibrantFloatingToolbarColors().fabContentColor, interactionSource?, content: @C ()): Unit
    @C fun StandardFloatingActionButton(onClick: () -> Unit, modifier, shape: Shape = FloatingActionButtonDefaults.shape, containerColor: Color = standardFloatingToolbarColors().fabContainerColor, contentColor: Color = standardFloatingToolbarColors().fabContentColor, interactionSource?, content: @C ()): Unit
    fun Modifier.floatingToolbarVerticalNestedScroll(expanded: Boolean, onExpand: () -> Unit, onCollapse: () -> Unit, expandScrollDistanceThreshold: Dp = ScrollDistanceThreshold, collapseScrollDistanceThreshold: Dp = ScrollDistanceThreshold, reverseLayout: Boolean = false): Modifier
    vals: ScrollDistanceThreshold: Dp
value class FloatingToolbarHorizontalFabPosition
    companion object
        val Start: FloatingToolbarHorizontalFabPosition
        val End: FloatingToolbarHorizontalFabPosition
value class FloatingToolbarVerticalFabPosition
    companion object
        val Top: FloatingToolbarVerticalFabPosition
        val Bottom: FloatingToolbarVerticalFabPosition
@C fun rememberFloatingToolbarState(initialOffsetLimit: Float = -Float.MAX_VALUE, initialOffset: Float = 0f, initialContentOffset: Float = 0f): FloatingToolbarState
interface FloatingToolbarState
    var offsetLimit: Float
    var offset: Float
    var contentOffset: Float
    companion object
fun FloatingToolbarState(initialOffsetLimit: Float, initialOffset: Float, initialContentOffset: Float): FloatingToolbarState
value class FloatingToolbarExitDirection
    companion object
        val Bottom: FloatingToolbarExitDirection
        val Top: FloatingToolbarExitDirection
        val Start: FloatingToolbarExitDirection
        val End: FloatingToolbarExitDirection
```

#### FAB und FAB-Menü

```kotlin
@C fun FloatingActionButtonMenu(expanded: Boolean, button: @C (), modifier, horizontalAlignment: Alignment.Horizontal = Alignment.End, content: @C FloatingActionButtonMenuScope.() -> Unit)
interface FloatingActionButtonMenuScope
    val horizontalAlignment: Alignment.Horizontal
@C fun FloatingActionButtonMenuScope.FloatingActionButtonMenuItem(onClick: () -> Unit, text: @C (), icon: @C (), modifier, containerColor: Color = MaterialTheme.colorScheme.primaryContainer, contentColor: Color = contentColorFor(containerColor))
@C fun ToggleFloatingActionButton(checked: Boolean, onCheckedChange: (Boolean) -> Unit, modifier, containerColor: (Float) -> Color = ToggleFloatingActionButtonDefaults.containerColor(), contentAlignment: Alignment = Alignment.TopEnd, containerSize: (Float) -> Dp = ToggleFloatingActionButtonDefaults.containerSize(), containerCornerRadius: (Float) -> Dp = ToggleFloatingActionButtonDefaults.containerCornerRadius(), content: @C ToggleFloatingActionButtonScope.() -> Unit)
object ToggleFloatingActionButtonDefaults
    fun containerSize(initialSize: Dp, finalSize: Dp = FabFinalSize): (Float) -> Dp
    fun containerSize(): (Float) -> Dp
    fun containerSizeMedium(): (Float) -> Dp
    fun containerSizeLarge(): (Float) -> Dp
    fun containerCornerRadius(initialSize: Dp, finalSize: Dp = FabFinalCornerRadius): (Float) -> Dp
    fun containerCornerRadius(): (Float) -> Dp
    fun containerCornerRadiusMedium(): (Float) -> Dp
    fun containerCornerRadiusLarge(): (Float) -> Dp
    fun iconSize(initialSize: Dp, finalSize: Dp = FabFinalIconSize): (Float) -> Dp
    fun iconSize(): (Float) -> Dp
    fun iconSizeMedium(): (Float) -> Dp
    fun iconSizeLarge(): (Float) -> Dp
    @C fun Modifier.animateIcon(checkedProgress: () -> Float, color: (Float) -> Color = iconColor(), size: (Float) -> Dp = iconSize()): Modifier
interface ToggleFloatingActionButtonScope
    val checkedProgress: Float
@C fun FloatingActionButton(onClick: () -> Unit, modifier, shape: Shape = FloatingActionButtonDefaults.shape, containerColor: Color = FloatingActionButtonDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), elevation: FloatingActionButtonElevation = FloatingActionButtonDefaults.elevation(), interactionSource?, content: @C ()): Unit
@C fun SmallFloatingActionButton(onClick: () -> Unit, modifier, shape: Shape = FloatingActionButtonDefaults.smallShape, containerColor: Color = FloatingActionButtonDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), elevation: FloatingActionButtonElevation = FloatingActionButtonDefaults.elevation(), interactionSource?, content: @C ())
@C fun MediumFloatingActionButton(onClick: () -> Unit, modifier, shape: Shape = FloatingActionButtonDefaults.mediumShape, containerColor: Color = FloatingActionButtonDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), elevation: FloatingActionButtonElevation = FloatingActionButtonDefaults.elevation(), interactionSource?, content: @C ())
@C fun LargeFloatingActionButton(onClick: () -> Unit, modifier, shape: Shape = FloatingActionButtonDefaults.largeShape, containerColor: Color = FloatingActionButtonDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), elevation: FloatingActionButtonElevation = FloatingActionButtonDefaults.elevation(), interactionSource?, content: @C ())
@C fun ExtendedFloatingActionButton(onClick: () -> Unit, modifier, shape: Shape = FloatingActionButtonDefaults.extendedFabShape, containerColor: Color = FloatingActionButtonDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), elevation: FloatingActionButtonElevation = FloatingActionButtonDefaults.elevation(), interactionSource?, content: @C RowScope.() -> Unit)
@C fun ExtendedFloatingActionButton(text: @C (), icon: @C (), onClick: () -> Unit, modifier, expanded: Boolean = true, shape: Shape = FloatingActionButtonDefaults.extendedFabShape, containerColor: Color = FloatingActionButtonDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), elevation: FloatingActionButtonElevation = FloatingActionButtonDefaults.elevation(), interactionSource?)
object FloatingActionButtonDefaults
    vals: MediumIconSize: Dp, LargeIconSize: Dp, shape: Shape, smallShape: Shape, mediumShape: Shape, largeShape: Shape, extendedFabShape: Shape, smallExtendedFabShape: Shape, mediumExtendedFabShape: Shape, largeExtendedFabShape: Shape
fun Modifier.animateFloatingActionButton(visible: Boolean, alignment: Alignment, targetScale: Float = FloatingActionButtonDefaults.ShowHideTargetScale, scaleAnimationSpec: AnimationSpec<Float>? = null, alphaAnimationSpec: AnimationSpec<Float>? = null): Modifier
```

#### LoadingIndicator (experimentell)

```kotlin
[EXPR] @C fun LoadingIndicator(progress: () -> Float, modifier, color: Color = LoadingIndicatorDefaults.indicatorColor, polygons: List<RoundedPolygon> = LoadingIndicatorDefaults.DeterminateIndicatorPolygons): Unit
[EXPR] @C fun LoadingIndicator(modifier, color: Color = LoadingIndicatorDefaults.indicatorColor, polygons: List<RoundedPolygon> = LoadingIndicatorDefaults.IndeterminateIndicatorPolygons): Unit
[EXPR] @C fun ContainedLoadingIndicator(progress: () -> Float, modifier, containerColor: Color = LoadingIndicatorDefaults.containedContainerColor, indicatorColor: Color = LoadingIndicatorDefaults.containedIndicatorColor, containerShape: Shape = LoadingIndicatorDefaults.containerShape, polygons: List<RoundedPolygon> = LoadingIndicatorDefaults.DeterminateIndicatorPolygons): Unit
[EXPR] @C fun ContainedLoadingIndicator(modifier, containerColor: Color = LoadingIndicatorDefaults.containedContainerColor, indicatorColor: Color = LoadingIndicatorDefaults.containedIndicatorColor, containerShape: Shape = LoadingIndicatorDefaults.containerShape, polygons: List<RoundedPolygon> = LoadingIndicatorDefaults.IndeterminateIndicatorPolygons): Unit
[EXPR] object LoadingIndicatorDefaults
    vals: ContainerWidth: Dp, ContainerHeight: Dp, IndicatorSize: Dp, containerShape: Shape
    @C val IndeterminateIndicatorPolygons: List<RoundedPolygon>
    val DeterminateIndicatorPolygons: List<RoundedPolygon>
```

#### Wavy Progress

```kotlin
@C fun LinearWavyProgressIndicator(progress: () -> Float, modifier, color: Color = WavyProgressIndicatorDefaults.indicatorColor, trackColor: Color = WavyProgressIndicatorDefaults.trackColor, stroke: Stroke = WavyProgressIndicatorDefaults.linearIndicatorStroke, trackStroke: Stroke = WavyProgressIndicatorDefaults.linearTrackStroke, gapSize: Dp = WavyProgressIndicatorDefaults.LinearIndicatorTrackGapSize, stopSize: Dp = WavyProgressIndicatorDefaults.LinearTrackStopIndicatorSize, amplitude: (progress: Float) -> Float = WavyProgressIndicatorDefaults.indicatorAmplitude, wavelength: Dp = WavyProgressIndicatorDefaults.LinearDeterminateWavelength, waveSpeed: Dp = wavelength)
@C fun LinearWavyProgressIndicator(modifier, color: Color = WavyProgressIndicatorDefaults.indicatorColor, trackColor: Color = WavyProgressIndicatorDefaults.trackColor, stroke: Stroke = WavyProgressIndicatorDefaults.linearIndicatorStroke, trackStroke: Stroke = WavyProgressIndicatorDefaults.linearTrackStroke, gapSize: Dp = WavyProgressIndicatorDefaults.LinearIndicatorTrackGapSize, amplitude: Float = 1f, wavelength: Dp = WavyProgressIndicatorDefaults.LinearIndeterminateWavelength, waveSpeed: Dp = wavelength)
@C fun CircularWavyProgressIndicator(progress: () -> Float, modifier, color: Color = WavyProgressIndicatorDefaults.indicatorColor, trackColor: Color = WavyProgressIndicatorDefaults.trackColor, stroke: Stroke = WavyProgressIndicatorDefaults.circularIndicatorStroke, trackStroke: Stroke = WavyProgressIndicatorDefaults.circularTrackStroke, gapSize: Dp = WavyProgressIndicatorDefaults.CircularIndicatorTrackGapSize, amplitude: (progress: Float) -> Float = WavyProgressIndicatorDefaults.indicatorAmplitude, wavelength: Dp = WavyProgressIndicatorDefaults.CircularWavelength, waveSpeed: Dp = wavelength)
@C fun CircularWavyProgressIndicator(modifier, color: Color = WavyProgressIndicatorDefaults.indicatorColor, trackColor: Color = WavyProgressIndicatorDefaults.trackColor, stroke: Stroke = WavyProgressIndicatorDefaults.circularIndicatorStroke, trackStroke: Stroke = WavyProgressIndicatorDefaults.circularTrackStroke, gapSize: Dp = WavyProgressIndicatorDefaults.CircularIndicatorTrackGapSize, amplitude: Float = 1f, wavelength: Dp = WavyProgressIndicatorDefaults.CircularWavelength, waveSpeed: Dp = wavelength)
object WavyProgressIndicatorDefaults
    val ProgressAnimationSpec: AnimationSpec<Float>
    @C val linearIndicatorStroke: Stroke
    val circularIndicatorStroke: Stroke
    val linearTrackStroke: Stroke
    val circularTrackStroke: Stroke
    vals: LinearDeterminateWavelength: Dp, LinearIndeterminateWavelength: Dp, LinearContainerHeight: Dp, LinearContainerWidth: Dp, LinearTrackStopIndicatorSize: Dp, CircularContainerSize: Dp, CircularWavelength: Dp, LinearIndicatorTrackGapSize: Dp, CircularIndicatorTrackGapSize: Dp
    val indicatorAmplitude: (progress: Float) -> Float = { progress ->
```

#### WideNavigationRail / ShortNavigationBar

```kotlin
@C fun WideNavigationRail(modifier, state: WideNavigationRailState = rememberWideNavigationRailState(), shape: Shape = WideNavigationRailDefaults.shape, colors: WideNavigationRailColors = WideNavigationRailDefaults.colors(), header: @C (() -> Unit)? = null, windowInsets: WindowInsets = WideNavigationRailDefaults.windowInsets, arrangement: Arrangement.Vertical = WideNavigationRailDefaults.arrangement, contentPadding: PaddingValues = WideNavigationRailDefaults.ContentPadding, content: @C ())
@C fun ModalWideNavigationRail(modifier, state: WideNavigationRailState = rememberWideNavigationRailState(), hideOnCollapse: Boolean = false, collapsedShape: Shape = WideNavigationRailDefaults.modalCollapsedShape, expandedShape: Shape = WideNavigationRailDefaults.modalExpandedShape, colors: WideNavigationRailColors = WideNavigationRailDefaults.colors(), header: @C (() -> Unit)? = null, expandedHeaderTopPadding: Dp = 0.dp, windowInsets: WindowInsets = WideNavigationRailDefaults.windowInsets, arrangement: Arrangement.Vertical = WideNavigationRailDefaults.arrangement, expandedProperties: ModalWideNavigationRailProperties = WideNavigationRailDefaults.ModalExpandedProperties, contentPadding: PaddingValues = WideNavigationRailDefaults.ContentPadding, content: @C ())
@C fun WideNavigationRailItem(selected: Boolean, onClick: () -> Unit, icon: @C (), label: @C (() -> Unit)?, railExpanded: Boolean, modifier, enabled: Boolean = true, iconPosition: NavigationItemIconPosition = WideNavigationRailItemDefaults.iconPositionFor(railExpanded), colors: NavigationItemColors = WideNavigationRailItemDefaults.colors(), interactionSource?, indicatorPadding: PaddingValues = WideNavigationRailItemDefaults.indicatorPadding(railExpanded = railExpanded))
object WideNavigationRailDefaults
    vals: shape: Shape
    @C val arrangement: Arrangement.Vertical
    val windowInsets: WindowInsets
    vals: modalCollapsedShape: Shape, modalExpandedShape: Shape
    @C val ModalExpandedProperties: ModalWideNavigationRailProperties
    @C fun colors(): WideNavigationRailColors
    @C fun colors(…Color = Unspecified): WideNavigationRailColors
    vals: ContentPadding: PaddingValues
object WideNavigationRailItemDefaults
    @C fun indicatorPadding(railExpanded: Boolean, collapsedPadding: PaddingValues = IndicatorCollapsedPadding, expandedPadding: PaddingValues = IndicatorExpandedPadding): PaddingValues
    fun iconPositionFor(railExpanded: Boolean): NavigationItemIconPosition
    @C fun colors(): NavigationItemColors
    @C fun colors(…Color = Unspecified): NavigationItemColors
    vals: IndicatorCollapsedPadding: PaddingValues, IndicatorExpandedPadding: PaddingValues
expect class ModalWideNavigationRailProperties(shouldDismissOnBackPress: Boolean = true)
    val shouldDismissOnBackPress: Boolean
enum class WideNavigationRailValue
interface WideNavigationRailState
    val isAnimating: Boolean
    val targetValue: WideNavigationRailValue
    val currentValue: WideNavigationRailValue
    suspend fun expand()
    suspend fun collapse()
    suspend fun toggle()
    suspend fun snapTo(targetValue: WideNavigationRailValue)
@C fun rememberWideNavigationRailState(initialValue: WideNavigationRailValue = WideNavigationRailValue.Collapsed ): WideNavigationRailState
@C fun ShortNavigationBar(modifier, containerColor: Color = ShortNavigationBarDefaults.containerColor, contentColor: Color = ShortNavigationBarDefaults.contentColor, windowInsets: WindowInsets = ShortNavigationBarDefaults.windowInsets, arrangement: ShortNavigationBarArrangement = ShortNavigationBarDefaults.arrangement, content: @C ())
value class ShortNavigationBarArrangement private constructor(private val value: Int)
    companion object
        val EqualWeight: ShortNavigationBarArrangement
        val Centered: ShortNavigationBarArrangement
@C fun ShortNavigationBarItem(selected: Boolean, onClick: () -> Unit, icon: @C (), label: @C (() -> Unit)?, modifier, enabled: Boolean = true, iconPosition: NavigationItemIconPosition = NavigationItemIconPosition.Top, colors: NavigationItemColors = ShortNavigationBarItemDefaults.colors(), interactionSource?)
object ShortNavigationBarDefaults
    @C val arrangement: ShortNavigationBarArrangement
    val windowInsets: WindowInsets
object ShortNavigationBarItemDefaults
    @C fun colors(): NavigationItemColors
    @C fun colors(…Color = Unspecified): NavigationItemColors
```

#### ListItem / SegmentedListItem

```kotlin
@C fun ListItem(modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), shapes: ListItemShapes = ListItemDefaults.shapes(), colors: ListItemColors = ListItemDefaults.colors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, content: @C ())
@C fun ListItem(onClick: () -> Unit, modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), onLongClick: (() -> Unit)? = null, onLongClickLabel: String? = null, shapes: ListItemShapes = ListItemDefaults.shapes(), colors: ListItemColors = ListItemDefaults.colors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, interactionSource?, content: @C ())
@C fun ListItem(selected: Boolean, onClick: () -> Unit, modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), onLongClick: (() -> Unit)? = null, onLongClickLabel: String? = null, shapes: ListItemShapes = ListItemDefaults.shapes(), colors: ListItemColors = ListItemDefaults.colors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, interactionSource?, content: @C ())
@C fun ListItem(checked: Boolean, onCheckedChange: (Boolean) -> Unit, modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), onLongClick: (() -> Unit)? = null, onLongClickLabel: String? = null, shapes: ListItemShapes = ListItemDefaults.shapes(), colors: ListItemColors = ListItemDefaults.colors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, interactionSource?, content: @C ())
@C fun SegmentedListItem(shapes: ListItemShapes, modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), colors: ListItemColors = ListItemDefaults.segmentedColors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, content: @C ())
@C fun SegmentedListItem(onClick: () -> Unit, shapes: ListItemShapes, modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), onLongClick: (() -> Unit)? = null, onLongClickLabel: String? = null, colors: ListItemColors = ListItemDefaults.segmentedColors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, interactionSource?, content: @C ())
@C fun SegmentedListItem(selected: Boolean, onClick: () -> Unit, shapes: ListItemShapes, modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), onLongClick: (() -> Unit)? = null, onLongClickLabel: String? = null, colors: ListItemColors = ListItemDefaults.segmentedColors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, interactionSource?, content: @C ())
@C fun SegmentedListItem(checked: Boolean, onCheckedChange: (Boolean) -> Unit, shapes: ListItemShapes, modifier, enabled: Boolean = true, leadingContent: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, overlineContent: @C (() -> Unit)? = null, supportingContent: @C (() -> Unit)? = null, verticalAlignment: Alignment.Vertical = ListItemDefaults.verticalAlignment(), onLongClick: (() -> Unit)? = null, onLongClickLabel: String? = null, colors: ListItemColors = ListItemDefaults.segmentedColors(), elevation: ListItemElevation = ListItemDefaults.elevation(), contentPadding: PaddingValues = ListItemDefaults.ContentPadding, interactionSource?, content: @C ())
object ListItemDefaults
    vals: ContentPadding: PaddingValues
    @C fun colors(): ListItemColors
    @C fun colors(…Color = Unspecified): ListItemColors
    @C fun segmentedColors(): ListItemColors
    @C fun segmentedColors(…Color = Unspecified): ListItemColors
    @C fun shapes(): ListItemShapes
    @C fun segmentedShapes(index: Int, count: Int, defaultShapes: ListItemShapes = shapes()): ListItemShapes
    vals: SegmentedGap: Dp
    @C fun verticalAlignment(): Alignment.Vertical
    @C fun colors(…Color = Unspecified): ListItemColors
```

#### Slider

```kotlin
@C fun Slider(state: SliderState, onValueChange: (Float) -> Unit, modifier, enabled: Boolean = true, onValueChangeFinished: (() -> Unit)? = null, colors: SliderColors = SliderDefaults.colors(), interactionSource: MutableInteractionSource = remember { MutableInteractionSource() }, thumb: @C (SliderState) -> Unit = { _ -> SliderDefaults.Thumb(interactionSource = interactionSource, colors = colors, enabled = enabled) }, track: @C (SliderState) -> Unit = { sliderState -> SliderDefaults.Track(colors = colors, enabled = enabled, sliderState = sliderState) })
@C fun VerticalSlider(state: SliderState, onValueChange: (Float) -> Unit, modifier, enabled: Boolean = true, onValueChangeFinished: (() -> Unit)? = null, topToBottom: Boolean = true, colors: SliderColors = SliderDefaults.colors(), interactionSource: MutableInteractionSource = remember { MutableInteractionSource() }, thumb: @C (SliderState) -> Unit = { _ -> SliderDefaults.Thumb(interactionSource = interactionSource, isVertical = true, colors = colors, enabled = enabled, thumbSize = VerticalThumbSize) }, track: @C (SliderState) -> Unit = { sliderState -> SliderDefaults.Track(colors = colors, enabled = enabled, sliderState = sliderState, trackCornerSize = Dp.Unspecified) })
@C fun RangeSlider(state: RangeSliderState, onValueChange: (ClosedFloatingPointRange<Float>) -> Unit, modifier, enabled: Boolean = true, onValueChangeFinished: (() -> Unit)? = null, colors: SliderColors = SliderDefaults.colors(), startThumbInteractionSource: MutableInteractionSource = remember { MutableInteractionSource() }, endThumbInteractionSource: MutableInteractionSource = remember { MutableInteractionSource() }, startThumb: @C (RangeSliderState) -> Unit = { SliderDefaults.Thumb(interactionSource = startThumbInteractionSource, colors = colors, enabled = enabled) }, endThumb: @C (RangeSliderState) -> Unit = { SliderDefaults.Thumb(interactionSource = endThumbInteractionSource, colors = colors, enabled = enabled) }, track: @C (RangeSliderState) -> Unit = { rangeSliderState -> SliderDefaults.Track(colors = colors, enabled = enabled, rangeSliderState = rangeSliderState) })
object SliderDefaults
    @C fun colors(): SliderColors
    @C fun colors(…Color = Unspecified): SliderColors
    @C fun Thumb(interactionSource: MutableInteractionSource, modifier, colors: SliderColors = colors(), enabled: Boolean = true, thumbSize: DpSize = ThumbSize): Unit
    @C fun Thumb(interactionSource: MutableInteractionSource, isVertical: Boolean, modifier, colors: SliderColors = colors(), enabled: Boolean = true, thumbSize: DpSize = if (isVertical) VerticalThumbSize else ThumbSize): Unit
    @C fun Track(sliderState: SliderState, modifier, enabled: Boolean = true, colors: SliderColors = colors(), drawStopIndicator: (DrawScope.(Offset) -> Unit)? = { drawStopIndicator(offset = it, color = colors.trackColor(enabled, active = true), size = TrackStopIndicatorSize) }, drawTick: DrawScope.(Offset, Color) -> Unit = { offset, color -> drawStopIndicator(offset = offset, color = color, size = TickSize) }, thumbTrackGapSize: Dp = ThumbTrackGapSize, trackInsideCornerSize: Dp = TrackInsideCornerSize)
    @C fun Track(sliderState: SliderState, trackCornerSize: Dp, modifier, enabled: Boolean = true, colors: SliderColors = colors(), drawStopIndicator: (DrawScope.(Offset) -> Unit)? = { drawStopIndicator(offset = it, color = colors.trackColor(enabled, active = true), size = TrackStopIndicatorSize) }, drawTick: DrawScope.(Offset, Color) -> Unit = { offset, color -> drawStopIndicator(offset = offset, color = color, size = TickSize) }, thumbTrackGapSize: Dp = ThumbTrackGapSize, trackInsideCornerSize: Dp = TrackInsideCornerSize)
    @C fun CenteredTrack(sliderState: SliderState, modifier, enabled: Boolean = true, colors: SliderColors = colors(), drawStopIndicator: (DrawScope.(Offset) -> Unit)? = { drawStopIndicator(offset = it, color = colors.trackColor(enabled, active = true), size = TrackStopIndicatorSize) }, drawTick: DrawScope.(Offset, Color) -> Unit = { offset, color -> drawStopIndicator(offset = offset, color = color, size = TickSize) }, thumbTrackGapSize: Dp = ThumbTrackGapSize, trackInsideCornerSize: Dp = TrackInsideCornerSize, trackCornerSize: Dp = Dp.Unspecified)
    fun DrawScope.drawStopIndicator(offset: Offset, size: Dp, color: Color)
    vals: TrackStopIndicatorSize: Dp, TickSize: Dp
class SliderState
    val steps: Int = 0,
    val trackRange: ClosedFloatingPointRange<Float> = 0f..1f,
    var value: Float
    @get:JvmName("shouldAutoSnap") var shouldAutoSnap: Boolean = true
    val coercedValueAsFraction: Float
    var isDragging: Boolean by mutableStateOf(false)
    companion object
@C fun rememberSliderState(value: Float = 0f, steps: Int = 0, trackRange: ClosedFloatingPointRange<Float> = 0f..1f): SliderState
class RangeSliderState
    val steps: Int = 0,
    val trackRange: ClosedFloatingPointRange<Float> = 0f..1f,
    var startValue: Float
    var endValue: Float
    companion object
@C fun rememberRangeSliderState(startValue: Float = 0f, endValue: Float = 1f, steps: Int = 0, trackRange: ClosedFloatingPointRange<Float> = 0f..1f): RangeSliderState
```

#### SearchBar

```kotlin
@C fun SearchBar(state: SearchBarState, inputField: @C (), modifier, shape: Shape = SearchBarDefaults.inputFieldShape, colors: SearchBarColors = SearchBarDefaults.colors(), tonalElevation: Dp = SearchBarDefaults.TonalElevation, shadowElevation: Dp = SearchBarDefaults.ShadowElevation)
[M3API] @C fun AppBarWithSearch(state: SearchBarState, inputField: @C (), modifier, navigationIcon: @C (() -> Unit)? = null, actions: @C (RowScope.() -> Unit)? = null, shape: Shape = SearchBarDefaults.inputFieldShape, colors: AppBarWithSearchColors = SearchBarDefaults.appBarWithSearchColors(), tonalElevation: Dp = SearchBarDefaults.TonalElevation, shadowElevation: Dp = SearchBarDefaults.ShadowElevation, contentPadding: PaddingValues = SearchBarDefaults.AppBarContentPadding, windowInsets: WindowInsets = SearchBarDefaults.windowInsets, scrollBehavior: SearchBarScrollBehavior? = null)
@C fun ExpandedFullScreenContainedSearchBar(state: SearchBarState, inputField: @C (), modifier, collapsedShape: Shape = SearchBarDefaults.inputFieldShape, colors: SearchBarColors = SearchBarDefaults.containedColors(state = state), tonalElevation: Dp = SearchBarDefaults.TonalElevation, shadowElevation: Dp = SearchBarDefaults.ShadowElevation, windowInsets: @C () -> WindowInsets = { SearchBarDefaults.fullScreenWindowInsets }, properties: DialogProperties = DialogProperties(), content: @C ColumnScope.() -> Unit)
@C fun ExpandedFullScreenSearchBar(state: SearchBarState, inputField: @C (), modifier, collapsedShape: Shape = SearchBarDefaults.inputFieldShape, colors: SearchBarColors = SearchBarDefaults.colors(), tonalElevation: Dp = SearchBarDefaults.TonalElevation, shadowElevation: Dp = SearchBarDefaults.ShadowElevation, windowInsets: @C () -> WindowInsets = { SearchBarDefaults.fullScreenWindowInsets }, properties: DialogProperties = DialogProperties(), content: @C ColumnScope.() -> Unit)
@C fun ExpandedDockedSearchBarWithGap(state: SearchBarState, inputField: @C (), modifier, shape: Shape = SearchBarDefaults.dockedShape, dropdownShape: Shape = SearchBarDefaults.dockedDropdownShape, dropdownGapSize: Dp = SearchBarDefaults.dockedDropdownGapSize, dropdownScrimColor: Color = SearchBarDefaults.dockedDropdownScrimColor, colors: SearchBarColors = SearchBarDefaults.colors(), tonalElevation: Dp = SearchBarDefaults.TonalElevation, shadowElevation: Dp = SearchBarDefaults.ShadowElevation, properties: PopupProperties = PopupProperties(focusable = true, clippingEnabled = false), content: @C ColumnScope.() -> Unit): Unit
@C fun ExpandedDockedSearchBar(state: SearchBarState, inputField: @C (), modifier, shape: Shape = SearchBarDefaults.dockedShape, colors: SearchBarColors = SearchBarDefaults.colors(), tonalElevation: Dp = SearchBarDefaults.TonalElevation, shadowElevation: Dp = SearchBarDefaults.ShadowElevation, properties: PopupProperties = PopupProperties(focusable = true, clippingEnabled = false), content: @C ColumnScope.() -> Unit): Unit
enum class SearchBarValue
class SearchBarState
    val progress: Float
    val isAnimating: Boolean
    val targetValue: SearchBarValue
    val currentValue: SearchBarValue by derivedStateOf
    suspend fun animateToExpanded()
    suspend fun animateToCollapsed()
    suspend fun snapTo(fraction: Float)
    companion object
@C fun rememberSearchBarState(initialValue: SearchBarValue = SearchBarValue.Collapsed, animationSpecForExpand: AnimationSpec<Float> = MotionSchemeKeyTokens.SlowSpatial.value(), animationSpecForCollapse: AnimationSpec<Float> = MotionSchemeKeyTokens.DefaultSpatial.value()): SearchBarState
@C fun rememberContainedSearchBarState(initialValue: SearchBarValue = SearchBarValue.Collapsed, animationSpecForExpand: AnimationSpec<Float> = MotionSchemeKeyTokens.FastSpatial.value(), animationSpecForCollapse: AnimationSpec<Float> = MotionSchemeKeyTokens.FastSpatial.value(), animationSpecForContentFadeIn: AnimationSpec<Float> = AnimationForContentFadeInSpec, animationSpecForContentFadeOut: AnimationSpec<Float> = AnimationForContentFadeOutSpec): SearchBarState
@C fun rememberSearchBarWithGapState(initialValue: SearchBarValue = SearchBarValue.Collapsed, animationSpecForExpand: AnimationSpec<Float> = MotionSchemeKeyTokens.DefaultSpatial.value(), animationSpecForCollapse: AnimationSpec<Float> = MotionSchemeKeyTokens.FastSpatial.value(), animationSpecForContentFadeIn: AnimationSpec<Float> = AnimationForContentFadeInSpec, animationSpecForContentFadeOut: AnimationSpec<Float> = AnimationForContentFadeOutSpec): SearchBarState
class SearchBarScrollState(initialScrollOffsetLimit: Float, initialScrollOffset: Float, initialContentOffset: Float)
    var scrollOffset: Float
    var scrollOffsetLimit: Float by mutableFloatStateOf(initialScrollOffsetLimit)
    var contentOffset: Float by mutableFloatStateOf(initialContentOffset)
    companion object
@C fun rememberSearchBarScrollState(initialScrollOffsetLimit: Float = -Float.MAX_VALUE, initialScrollOffset: Float = 0f, initialContentOffset: Float = 0f): SearchBarScrollState
interface SearchBarScrollBehavior
    val scrollState: SearchBarScrollState
    val nestedScrollConnection: NestedScrollConnection
    val searchBarScrollBehaviorModifier: Modifier
object SearchBarDefaults
    vals: TonalElevation: Dp, ShadowElevation: Dp, InputFieldHeight: Dp, inputFieldShape: Shape, fullScreenShape: Shape, dockedShape: Shape, dockedDropdownShape: Shape, dockedDropdownGapSize: Dp, AppBarContentPadding: PaddingValues
    val windowInsets: WindowInsets
    val fullScreenWindowInsets: WindowInsets
    @C fun enterAlwaysSearchBarScrollBehavior(scrollState: SearchBarScrollState = rememberSearchBarScrollState(), canScroll: () -> Boolean = { true }, snapAnimationSpec: AnimationSpec<Float> = MotionSchemeKeyTokens.DefaultEffects.value(), flingAnimationSpec: DecayAnimationSpec<Float> = rememberSplineBasedDecay(), reverseLayout: Boolean = false): SearchBarScrollBehavior
    @C fun colors(containerColor: Color = SearchBarTokens.ContainerColor.value, dividerColor: Color = SearchViewTokens.DividerColor.value, inputFieldColors: TextFieldColors = inputFieldColors()): SearchBarColors
    @C fun containedColors(state: SearchBarState): SearchBarColors
    [M3API] @C fun appBarWithSearchColors(searchBarColors: SearchBarColors = colors(), scrolledSearchBarContainerColor: Color = ColorSchemeKeyTokens.SurfaceContainerHighest.value, appBarContainerColor: Color = AppBarTokens.ContainerColor.value, scrolledAppBarContainerColor: Color = AppBarTokens.OnScrollContainerColor.value, appBarNavigationIconColor: Color = AppBarTokens.LeadingIconColor.value, appBarActionIconColor: Color = AppBarTokens.TrailingIconColor.value): AppBarWithSearchColors
    @C fun inputFieldColors(…Color = Unspecified): TextFieldColors
    @C fun InputField(textFieldState: TextFieldState, searchBarState: SearchBarState, onSearch: (String) -> Unit, modifier, enabled: Boolean = true, readOnly: Boolean = false, textStyle: TextStyle = LocalTextStyle.current, placeholder: @C (() -> Unit)? = null, leadingIcon: @C (() -> Unit)? = null, trailingIcon: @C (() -> Unit)? = null, prefix: @C (() -> Unit)? = null, suffix: @C (() -> Unit)? = null, inputTransformation: InputTransformation? = null, outputTransformation: OutputTransformation? = null, scrollState: ScrollState = rememberScrollState(), shape: Shape = inputFieldShape, colors: TextFieldColors = inputFieldColors(), interactionSource?, keyboardOptions: KeyboardOptions = KeyboardOptions.Default, lineLimits: TextFieldLineLimits = TextFieldLineLimits.SingleLine)
```

#### BottomSheets (experimentell)

```kotlin
[M3API] @C fun BottomSheet(modifier, state: SheetState = rememberBottomSheetState(initialValue = Hidden), onDismissRequest: () -> Unit = {}, maxWidth: Dp = BottomSheetDefaults.SheetMaxWidth, gesturesEnabled: Boolean = true, backHandlerEnabled: Boolean = true, dragHandle: @C (() -> Unit)? = { BottomSheetDefaults.DragHandle() }, contentWindowInsets: @C () -> WindowInsets = { BottomSheetDefaults.standardWindowInsets }, shape: Shape = BottomSheetDefaults.ExpandedShape, containerColor: Color = BottomSheetDefaults.ContainerColor, contentColor: Color = contentColorFor(containerColor), tonalElevation: Dp = BottomSheetDefaults.Elevation, shadowElevation: Dp = 0.dp, content: @C ColumnScope.() -> Unit)
[M3API] @C fun ModalBottomSheet(onDismissRequest: () -> Unit, modifier, sheetState: SheetState = rememberBottomSheetState(initialValue = Hidden), sheetMaxWidth: Dp = BottomSheetDefaults.SheetMaxWidth, sheetGesturesEnabled: Boolean = true, shape: Shape = BottomSheetDefaults.ExpandedShape, containerColor: Color = BottomSheetDefaults.ContainerColor, contentColor: Color = contentColorFor(containerColor), tonalElevation: Dp = 0.dp, scrimColor: Color = BottomSheetDefaults.ScrimColor, dragHandle: @C (() -> Unit)? = { BottomSheetDefaults.DragHandle() }, contentWindowInsets: @C () -> WindowInsets = { BottomSheetDefaults.modalWindowInsets }, properties: ModalBottomSheetProperties = ModalBottomSheetProperties(), content: @C ColumnScope.() -> Unit)
[M3API] expect class ModalBottomSheetProperties(shouldDismissOnBackPress: Boolean = true, shouldDismissOnClickOutside: Boolean = true)
    val shouldDismissOnBackPress: Boolean
    val shouldDismissOnClickOutside: Boolean
[M3API] expect object ModalBottomSheetDefaults
    val properties: ModalBottomSheetProperties
[M3API] class SheetState
    val currentValue: SheetValue
    val targetValue: SheetValue
    val isVisible: Boolean
    val isAnimationRunning: Boolean
    fun requireOffset(): Float
    val hasExpandedState: Boolean
    val hasPartiallyExpandedState: Boolean
    suspend fun expand()
    suspend fun partialExpand()
    suspend fun show()
    suspend fun hide()
    companion object
[M3API] enum class SheetValue
[M3API] object BottomSheetDefaults
    vals: HiddenShape: Shape, ExpandedShape: Shape, Elevation: Dp, SheetPeekHeight: Dp, SheetMaxWidth: Dp
    val standardWindowInsets: WindowInsets
    @C val modalWindowInsets: WindowInsets
    @C fun DragHandle(modifier, width: Dp = SheetBottomTokens.DockedDragHandleWidth, height: Dp = SheetBottomTokens.DockedDragHandleHeight, shape: Shape = MaterialTheme.shapes.extraLarge, color: Color = SheetBottomTokens.DockedDragHandleColor.value)
[M3API] @C fun rememberBottomSheetState(initialValue: SheetValue, enabledValues: Set<SheetValue> = setOf(Hidden, PartiallyExpanded, Expanded), confirmValueChange: (SheetValue) -> Boolean = { true }): SheetState
[M3API] @C fun BottomSheetScaffold(sheetContent: @C ColumnScope.() -> Unit, modifier, scaffoldState: BottomSheetScaffoldState = rememberBottomSheetScaffoldState(), sheetPeekHeight: Dp = BottomSheetDefaults.SheetPeekHeight, sheetMaxWidth: Dp = BottomSheetDefaults.SheetMaxWidth, sheetShape: Shape = BottomSheetDefaults.ExpandedShape, sheetContainerColor: Color = BottomSheetDefaults.ContainerColor, sheetContentColor: Color = contentColorFor(sheetContainerColor), sheetTonalElevation: Dp = 0.dp, sheetShadowElevation: Dp = BottomSheetDefaults.Elevation, sheetDragHandle: @C (() -> Unit)? = { BottomSheetDefaults.DragHandle() }, sheetSwipeEnabled: Boolean = true, topBar: @C (() -> Unit)? = null, snackbarHost: @C (SnackbarHostState) -> Unit = { SnackbarHost(it) }, containerColor: Color = MaterialTheme.colorScheme.surface, contentColor: Color = contentColorFor(containerColor), content: @C (PaddingValues) -> Unit)
[M3API] class BottomSheetScaffoldState(val bottomSheetState: SheetState, val snackbarHostState: SnackbarHostState)
[M3API] @C fun rememberBottomSheetScaffoldState(bottomSheetState: SheetState = rememberBottomSheetState(initialValue = PartiallyExpanded, enabledValues = setOf(PartiallyExpanded, Expanded)), snackbarHostState: SnackbarHostState = remember { SnackbarHostState() }): BottomSheetScaffoldState
```

#### TopAppBar / BottomAppBar

```kotlin
@C fun TopAppBar(title: @C (), modifier, navigationIcon: @C () = {}, actions: @C RowScope.() -> Unit = {}, expandedHeight: Dp = TopAppBarDefaults.TopAppBarExpandedHeight, windowInsets: WindowInsets = TopAppBarDefaults.windowInsets, colors: TopAppBarColors = TopAppBarDefaults.topAppBarColors(), scrollBehavior: TopAppBarScrollBehavior? = null): Unit
@C fun TopAppBar(title: @C (), modifier, navigationIcon: @C () = {}, actions: @C RowScope.() -> Unit = {}, expandedHeight: Dp = TopAppBarDefaults.TopAppBarExpandedHeight, windowInsets: WindowInsets = TopAppBarDefaults.windowInsets, colors: TopAppBarColors = TopAppBarDefaults.topAppBarColors(), scrollBehavior: TopAppBarScrollBehavior? = null, contentPadding: PaddingValues = TopAppBarDefaults.ContentPadding): Unit
@C fun TopAppBar(title: @C (), subtitle: @C (), modifier, navigationIcon: @C () = {}, actions: @C RowScope.() -> Unit = {}, titleHorizontalAlignment: Alignment.Horizontal = Alignment.Start, expandedHeight: Dp = TopAppBarDefaults.TopAppBarExpandedHeight, windowInsets: WindowInsets = TopAppBarDefaults.windowInsets, colors: TopAppBarColors = TopAppBarDefaults.topAppBarColors(), scrollBehavior: TopAppBarScrollBehavior? = null, contentPadding: PaddingValues = TopAppBarDefaults.ContentPadding): Unit
@C fun MediumFlexibleTopAppBar(title: @C (), modifier, subtitle: (@C ())? = null, navigationIcon: @C () = {}, actions: @C RowScope.() -> Unit = {}, titleHorizontalAlignment: Alignment.Horizontal = Alignment.Start, collapsedHeight: Dp = TopAppBarDefaults.MediumAppBarCollapsedHeight, expandedHeight: Dp = if (subtitle != null) { TopAppBarDefaults.MediumFlexibleAppBarWithSubtitleExpandedHeight } else { TopAppBarDefaults.MediumFlexibleAppBarWithoutSubtitleExpandedHeight }, windowInsets: WindowInsets = TopAppBarDefaults.windowInsets, colors: TopAppBarColors = TopAppBarDefaults.topAppBarColors(), scrollBehavior: TopAppBarScrollBehavior? = null): Unit
@C fun LargeFlexibleTopAppBar(title: @C (), modifier, subtitle: (@C ())? = null, navigationIcon: @C () = {}, actions: @C RowScope.() -> Unit = {}, titleHorizontalAlignment: Alignment.Horizontal = Alignment.Start, collapsedHeight: Dp = TopAppBarDefaults.LargeAppBarCollapsedHeight, expandedHeight: Dp = if (subtitle != null) { TopAppBarDefaults.LargeFlexibleAppBarWithSubtitleExpandedHeight } else { TopAppBarDefaults.LargeFlexibleAppBarWithoutSubtitleExpandedHeight }, windowInsets: WindowInsets = TopAppBarDefaults.windowInsets, colors: TopAppBarColors = TopAppBarDefaults.topAppBarColors(), scrollBehavior: TopAppBarScrollBehavior? = null): Unit
@C fun TwoRowsTopAppBar(title: @C (expanded: Boolean) -> Unit, modifier, subtitle: (@C (expanded: Boolean) -> Unit)? = null, navigationIcon: @C () = {}, actions: @C RowScope.() -> Unit = {}, titleHorizontalAlignment: Alignment.Horizontal = Alignment.Start, collapsedHeight: Dp = Dp.Unspecified, expandedHeight: Dp = Dp.Unspecified, windowInsets: WindowInsets = TopAppBarDefaults.windowInsets, colors: TopAppBarColors = TopAppBarDefaults.topAppBarColors(), scrollBehavior: TopAppBarScrollBehavior? = null)
@C fun BottomAppBar(actions: @C RowScope.() -> Unit, modifier, floatingActionButton: @C (() -> Unit)? = null, containerColor: Color = BottomAppBarDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), tonalElevation: Dp = BottomAppBarDefaults.ContainerElevation, contentPadding: PaddingValues = BottomAppBarDefaults.ContentPadding, windowInsets: WindowInsets = BottomAppBarDefaults.windowInsets, scrollBehavior: BottomAppBarScrollBehavior? = null): Unit
@C fun BottomAppBar(modifier, containerColor: Color = BottomAppBarDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), tonalElevation: Dp = BottomAppBarDefaults.ContainerElevation, contentPadding: PaddingValues = BottomAppBarDefaults.ContentPadding, windowInsets: WindowInsets = BottomAppBarDefaults.windowInsets, scrollBehavior: BottomAppBarScrollBehavior? = null, content: @C RowScope.() -> Unit)
@C fun FlexibleBottomAppBar(modifier, containerColor: Color = BottomAppBarDefaults.containerColor, contentColor: Color = contentColorFor(containerColor), contentPadding: PaddingValues = BottomAppBarDefaults.FlexibleContentPadding, horizontalArrangement: Arrangement.Horizontal = BottomAppBarDefaults.FlexibleHorizontalArrangement, expandedHeight: Dp = BottomAppBarDefaults.FlexibleBottomAppBarHeight, windowInsets: WindowInsets = BottomAppBarDefaults.windowInsets, scrollBehavior: BottomAppBarScrollBehavior? = null, content: @C RowScope.() -> Unit)
interface TopAppBarScrollBehavior
    val state: TopAppBarState
    val isPinned: Boolean
    val snapAnimationSpec: AnimationSpec<Float>?
    val flingAnimationSpec: DecayAnimationSpec<Float>?
    val nestedScrollConnection: NestedScrollConnection
object TopAppBarDefaults
    @C fun topAppBarColors(): TopAppBarColors
    @C fun topAppBarColors(…Color = Unspecified): TopAppBarColors
    vals: ContentPadding: PaddingValues
    val windowInsets: WindowInsets
    val snapAnimationSpec: AnimationSpec<Float>
    @C val flingAnimationSpec: DecayAnimationSpec<Float>
    @C fun pinnedScrollBehavior(state: TopAppBarState = rememberTopAppBarState(), canScroll: () -> Boolean = { true }): TopAppBarScrollBehavior
    @C fun pinnedScrollBehavior(scrollableState: ScrollableState, state: TopAppBarState = rememberTopAppBarState(), canScroll: () -> Boolean = { true }): TopAppBarScrollBehavior
    @C fun enterAlwaysScrollBehavior(state: TopAppBarState = rememberTopAppBarState(), canScroll: () -> Boolean = { true }, snapAnimationSpec: AnimationSpec<Float>? = TopAppBarDefaults.snapAnimationSpec, flingAnimationSpec: DecayAnimationSpec<Float>? = TopAppBarDefaults.flingAnimationSpec): TopAppBarScrollBehavior
    @C fun enterAlwaysScrollBehavior(scrollableState: ScrollableState, state: TopAppBarState = rememberTopAppBarState(), canScroll: () -> Boolean = { true }, snapAnimationSpec: AnimationSpec<Float>? = TopAppBarDefaults.snapAnimationSpec, flingAnimationSpec: DecayAnimationSpec<Float>? = TopAppBarDefaults.flingAnimationSpec): TopAppBarScrollBehavior
    @C fun exitUntilCollapsedScrollBehavior(state: TopAppBarState = rememberTopAppBarState(), canScroll: () -> Boolean = { true }, snapAnimationSpec: AnimationSpec<Float>? = TopAppBarDefaults.snapAnimationSpec, flingAnimationSpec: DecayAnimationSpec<Float>? = TopAppBarDefaults.flingAnimationSpec): TopAppBarScrollBehavior
    vals: TopAppBarExpandedHeight: Dp, MediumAppBarCollapsedHeight: Dp, MediumAppBarExpandedHeight: Dp, MediumFlexibleAppBarWithoutSubtitleExpandedHeight: Dp, MediumFlexibleAppBarWithSubtitleExpandedHeight: Dp, LargeAppBarCollapsedHeight: Dp, LargeAppBarExpandedHeight: Dp, LargeFlexibleAppBarWithoutSubtitleExpandedHeight: Dp, LargeFlexibleAppBarWithSubtitleExpandedHeight: Dp
@C fun rememberTopAppBarState(initialHeightOffsetLimit: Float = -Float.MAX_VALUE, initialHeightOffset: Float = 0f, initialContentOffset: Float = 0f): TopAppBarState
class TopAppBarState(initialHeightOffsetLimit: Float, initialHeightOffset: Float, initialContentOffset: Float)
    var heightOffsetLimit: Float = initialHeightOffsetLimit
    var heightOffset: Float
    var contentOffset: Float by mutableFloatStateOf(initialContentOffset)
    val collapsedFraction: Float
    val overlappedFraction: Float
    companion object
interface BottomAppBarScrollBehavior
    val state: BottomAppBarState
    val isPinned: Boolean
    val snapAnimationSpec: AnimationSpec<Float>?
    val flingAnimationSpec: DecayAnimationSpec<Float>?
    val nestedScrollConnection: NestedScrollConnection
object BottomAppBarDefaults
    vals: ContainerElevation: Dp, ContentPadding: PaddingValues
    val windowInsets: WindowInsets
    vals: FlexibleContentPadding: PaddingValues, FlexibleBottomAppBarHeight: Dp
    val FlexibleHorizontalArrangement: Arrangement.Horizontal = Arrangement.SpaceBetween
    val FlexibleFixedHorizontalArrangement: Arrangement.Horizontal
    val snapAnimationSpec: AnimationSpec<Float>
    @C val flingAnimationSpec: DecayAnimationSpec<Float>
    @C fun exitAlwaysScrollBehavior(state: BottomAppBarState = rememberBottomAppBarState(), canScroll: () -> Boolean = { true }, snapAnimationSpec: AnimationSpec<Float>? = BottomAppBarDefaults.snapAnimationSpec, flingAnimationSpec: DecayAnimationSpec<Float>? = BottomAppBarDefaults.flingAnimationSpec): BottomAppBarScrollBehavior
@C fun rememberBottomAppBarState(initialHeightOffsetLimit: Float = -Float.MAX_VALUE, initialHeightOffset: Float = 0f, initialContentOffset: Float = 0f): BottomAppBarState
interface BottomAppBarState
    var heightOffsetLimit: Float
    var heightOffset: Float
    var contentOffset: Float
    val collapsedFraction: Float
    companion object
fun BottomAppBarState(initialHeightOffsetLimit: Float = -Float.MAX_VALUE, initialHeightOffset: Float = 0f, initialContentOffset: Float = 0f): BottomAppBarState
```

#### Menüs

```kotlin
@C expect fun DropdownMenu(expanded: Boolean, onDismissRequest: () -> Unit, modifier, offset: DpOffset = DpOffset(0.dp, 0.dp), scrollState: ScrollState = rememberScrollState(), properties: PopupProperties = MenuDefaults.DefaultMenuProperties, shape: Shape = MenuDefaults.shape, containerColor: Color = MenuDefaults.containerColor, tonalElevation: Dp = MenuDefaults.TonalElevation, shadowElevation: Dp = MenuDefaults.ShadowElevation, border: BorderStroke? = null, content: @C ColumnScope.() -> Unit)
@C fun DropdownMenuPopup(expanded: Boolean, onDismissRequest: () -> Unit, modifier, popupPositionProvider: DropdownMenuPopupPositionProvider = MenuDefaults.rememberDropdownMenuPopupPositionProvider(MenuAnchorPosition.Below), properties: PopupProperties = MenuDefaults.DefaultMenuProperties, content: @C ColumnScope.() -> Unit)
@C fun DropdownMenuGroup(shapes: MenuGroupShapes, modifier, containerColor: Color = MenuDefaults.groupStandardContainerColor, tonalElevation: Dp = MenuDefaults.TonalElevation, shadowElevation: Dp = MenuDefaults.ShadowElevation, border: BorderStroke? = null, contentPadding: PaddingValues = MenuDefaults.DropdownMenuGroupContentPadding, interactionSource?, content: @C ColumnScope.() -> Unit)
@C expect fun DropdownMenuItem(text: @C (), onClick: () -> Unit, modifier, leadingIcon: @C (() -> Unit)? = null, trailingIcon: @C (() -> Unit)? = null, enabled: Boolean = true, colors: MenuItemColors = MenuDefaults.itemColors(), contentPadding: PaddingValues = MenuDefaults.DropdownMenuItemContentPadding, interactionSource?)
@C fun DropdownMenuItem(onClick: () -> Unit, text: @C (), shape: Shape, modifier, leadingIcon: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, supportingText: @C (() -> Unit)? = null, enabled: Boolean = true, colors: MenuItemColors = MenuDefaults.itemColors(), horizontalArrangement: Arrangement.Horizontal = MenuDefaults.DropdownMenuItemHorizontalArrangement, contentPadding: PaddingValues = MenuDefaults.DropdownMenuSelectableItemContentPadding, interactionSource?)
@C fun CheckableDropdownMenuItem(checked: Boolean, onCheckedChange: (Boolean) -> Unit, text: @C (), shapes: MenuItemShapes, modifier, leadingIcon: @C (() -> Unit)? = null, checkedLeadingIcon: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, supportingText: @C (() -> Unit)? = null, enabled: Boolean = true, colors: SelectableMenuItemColors = MenuDefaults.selectableItemColors(), horizontalArrangement: Arrangement.Horizontal = MenuDefaults.DropdownMenuItemHorizontalArrangement, contentPadding: PaddingValues = MenuDefaults.DropdownMenuSelectableItemContentPadding, interactionSource?)
@C fun SelectableDropdownMenuItem(selected: Boolean, onClick: () -> Unit, text: @C (), shapes: MenuItemShapes, modifier, leadingIcon: @C (() -> Unit)? = null, selectedLeadingIcon: @C (() -> Unit)? = null, trailingContent: @C (() -> Unit)? = null, supportingText: @C (() -> Unit)? = null, enabled: Boolean = true, colors: SelectableMenuItemColors = MenuDefaults.selectableItemColors(), horizontalArrangement: Arrangement.Horizontal = MenuDefaults.DropdownMenuItemHorizontalArrangement, contentPadding: PaddingValues = MenuDefaults.DropdownMenuSelectableItemContentPadding, interactionSource?)
class MenuGroupShapes(val shape: Shape, val inactiveShape: Shape)
interface MenuPositionScope
    val anchorBounds: IntRect
    val windowSize: IntSize
    val menuSize: IntSize
    val layoutDirection: LayoutDirection
class MenuAnchorPosition
    companion object
        val Above: MenuAnchorPosition
        val Below: MenuAnchorPosition
        val Left: MenuAnchorPosition
        val Right: MenuAnchorPosition
        val Start: MenuAnchorPosition
        val End: MenuAnchorPosition
        fun Custom(xCandidates: MenuPositionScope.() -> IntList, yCandidates: MenuPositionScope.() -> IntList): MenuAnchorPosition
interface DropdownMenuPopupPositionProvider : PopupPositionProvider
    val transformOrigin: TransformOrigin
```

#### PullToRefresh

```kotlin
@C fun PullToRefreshBox(isRefreshing: Boolean, onRefresh: () -> Unit, modifier, state: PullToRefreshState = rememberPullToRefreshState(), contentAlignment: Alignment = Alignment.TopStart, indicator: @C BoxScope.() -> Unit = { Indicator(modifier = Modifier.align(Alignment.TopCenter), isRefreshing = isRefreshing, state = state) }, enabled: Boolean = true, threshold: Dp = PullToRefreshDefaults.PositionalThreshold, content: @C BoxScope.() -> Unit)
fun Modifier.pullToRefresh(isRefreshing: Boolean, state: PullToRefreshState, enabled: Boolean = true, threshold: Dp = PullToRefreshDefaults.PositionalThreshold, onRefresh: () -> Unit): Modifier
object PullToRefreshDefaults
    vals: indicatorShape: Shape, PositionalThreshold: Dp, IndicatorMaxDistance: Dp, Elevation: Dp, LoadingIndicatorElevation: Dp
    @C fun IndicatorBox(state: PullToRefreshState, isRefreshing: Boolean, modifier, maxDistance: Dp = IndicatorMaxDistance, shape: Shape = indicatorShape, containerColor: Color = Color.Unspecified, elevation: Dp = Elevation, content: @C BoxScope.() -> Unit)
    @C fun Indicator(state: PullToRefreshState, isRefreshing: Boolean, modifier, containerColor: Color = this.indicatorContainerColor, color: Color = this.indicatorColor, maxDistance: Dp = IndicatorMaxDistance)
    [EXPR] @C fun LoadingIndicator(state: PullToRefreshState, isRefreshing: Boolean, modifier, containerColor: Color = this.loadingIndicatorContainerColor, color: Color = this.loadingIndicatorColor, elevation: Dp = LoadingIndicatorElevation, maxDistance: Dp = IndicatorMaxDistance)
interface PullToRefreshState
    @get:FloatRange(from = 0.0) val distanceFraction: Float
    val isAnimating: Boolean
    suspend fun animateToThreshold()
    suspend fun animateToHidden()
    suspend fun snapTo(targetValue: Float)
@C fun rememberPullToRefreshState(): PullToRefreshState
fun PullToRefreshState(): PullToRefreshState
```

## 3. Live Updates (Android 16/17)

### 3.1 Bedingungen für die Hochstufung

Quelle: DAC/develop/ui/views/notifications/live-update

- Manifest: `android.permission.POST_PROMOTED_NOTIFICATIONS` (keine Laufzeitabfrage). Der normale `POST_NOTIFICATIONS`-Dialog bleibt davon unberührt.
- `setRequestPromotedOngoing(true)`, `setOngoing(true)`, `contentTitle` gesetzt.
- Stil: Standard, BigTextStyle, CallStyle, **ProgressStyle** oder MetricStyle (neu in API 37).
- Verboten: RemoteViews, Gruppen-Zusammenfassung, `setColorized(true)`, Kanal mit `IMPORTANCE_MIN`.
- Aktive Navigation ist als passender Anwendungsfall ausdrücklich genannt. Vom Nutzer weggewischte Live Updates nicht erneut posten (`setDeleteIntent`).
- Prüfen: `NotificationManagerCompat.canPostPromotedNotifications()` (unter API 36 immer `false`), `Notification.hasPromotableCharacteristics()`. Einstellung öffnen: `Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS`; `ActivityNotFoundException` abfangen.
- **Hersteller dürfen zusätzliche Kriterien verlangen.**

Statuschip: Icon plus `setShortCriticalText`, höchstens 96 dp breit; unter 7 Zeichen wird der Text ganz gezeigt. `"120 m"` passt.

### 3.2 API

core 1.20.0 enthält alles (Quelltext); `NotificationCompat.ProgressStyle` wirkt ab API 36, darunter normale Darstellung. Build:

```kotlin
NotificationCompat.Builder(ctx, "nav").setSmallIcon(…).setContentTitle("Links abbiegen").setContentText("in 120 m")
    .setOngoing(true).setOnlyAlertOnce(true).setCategory(NotificationCompat.CATEGORY_NAVIGATION)
    .setRequestPromotedOngoing(true).setShortCriticalText("120 m")
    .setStyle(NotificationCompat.ProgressStyle()
        .setProgressSegments(listOf(Segment(400).setColor(…), Segment(600)))      // Summe der Längen = Maximum
        .setProgressPoints(listOf(Point(400).setSemanticStyle(NotificationCompat.SEMANTIC_STYLE_CAUTION)))
        .setProgress(250).setStyledByProgress(true))   // dazu setProgressTrackerIcon/StartIcon/EndIcon(IconCompat), setProgressIndeterminate
```

- Semantische Farben (`SEMANTIC_STYLE_INFO/SAFE/CAUTION/DANGER`) wirken erst ab API 37. DAC/about/versions/17/features
- `MetricStyle`: bis zu 3 Kennzahlen, ab API 37, z. B. Restzeit/Reststrecke (core-Quelltext).

### 3.3 Nothing OS

- Nothing OS 4.0 (Android 16) führte „Glyph Progress“ ein, gekoppelt an Android-16-Live-Updates; Nothing: „no longer limited to specific partnerships“, zugleich „will begin integrating most apps that support this feature into Glyph Progress“. Ob jede Fremd-App automatisch erscheint, ist **nicht belegt**. https://9to5google.com/2025/11/21/nothing-begins-android-16-rollout-with-live-updates-in-glyph-redesign-new-features/
- Nothing OS 5.0 (Android 17) nennt „Refined Live Updates with an enhanced status bar experience for ongoing activities“. https://nothing.community/d/64945
- Im README des Glyph-SDK steht nichts zu Live Updates. Ab Android 16 braucht das Glyph-SDK keinen API-Key mehr, das README rät aber dringend, den `NothingKey`-Eintrag im Manifest zu behalten. https://github.com/Nothing-Developer-Programme/Glyph-Developer-Kit
- Fazit: Standard-API benutzen, auf dem Gerät `FLAG_PROMOTED_ONGOING` prüfen. Zusatzkriterien von Nothing: nicht belegt.

## 4. Foreground Service, Standort, Android 17

### 4.1 FGS-Typ `location`

- Manifest: `foregroundServiceType="location"`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`; zur Laufzeit COARSE oder FINE erteilt und Standort eingeschaltet. DAC/develop/background-work/services/fgs/service-types
- Ab targetSdk 34 prüft das System beim Erzeugen; aus dem Hintergrund gibt es `SecurityException`. Also starten, **solange eine Activity sichtbar ist**. Ausnahmen für while-in-use: Interaktion mit Benachrichtigung oder Widget, PendingIntent einer *anderen*, sichtbaren App. **Doku widersprüchlich:** Die Typen-Seite sagt ohne diese Ausnahmen, ein location-FGS sei aus dem Hintergrund nur mit `ACCESS_BACKGROUND_LOCATION` möglich (DAC/develop/background-work/services/fgs/service-types). `ACCESS_BACKGROUND_LOCATION` ist bei Start aus dem Vordergrund nicht nötig. DAC/develop/background-work/services/fgs/restrictions-bg-start
- `checkSelfPermission` meldet auch im Hintergrund GRANTED, taugt also nicht als Vorprüfung; Ausnahme abfangen (gleiche Quelle).
- Ein Zeitlimit für `location` nennt die Dokumentation nicht (Limits betreffen u. a. `mediaProcessing`, `shortService`).
- **Neustart nach Prozess-Tod:** Offiziell wird nur `START_STICKY` allgemein beschrieben; das Verhalten für location-FGS ist **nicht dokumentiert**. Im Android-17-Quelltext bleibt die while-in-use-Erlaubnis im `ServiceRecord` erhalten: `setFgsRestrictionLocked` überschreibt nur abgelehnte Werte, zurückgesetzt wird bei `stopForeground`, beim Beenden des Dienstes und wenn ein per `startService` gestarteter Dienst sein erstes `startForeground` zu spät aufruft. Ein Sticky-Neustart dürfte daher wieder Standort bekommen. AOSP-Base/services/core/java/com/android/server/am/ActiveServices.java
- Konsequenz: `START_STICKY` (Intent ist dann `null`), Routenzustand laufend auf Platte, `startForeground` sofort und in try/catch; bei Ablehnung eine normale Benachrichtigung „Navigation fortsetzen“ zeigen, deren Antippen die **Activity** öffnet (`PendingIntent.getActivity`); die startet den FGS sichtbar. Das ist in jeder Lesart der Doku erlaubt, ein direkter Dienststart aus der Benachrichtigung nicht eindeutig. Während der Navigation nicht zwischendurch `stopForeground` aufrufen.

### 4.2 Audio-Härtung in Android 17 (wichtig für Ansagen)

Für alle Apps auf Android 17: Ton im Hintergrund nur mit laufendem FGS (nicht `shortService`). Mit targetSdk 37 muss der FGS while-in-use-fähig sein. Sonst wird Wiedergabe stumm geschaltet, `requestAudioFocus` liefert `AUDIOFOCUS_REQUEST_FAILED`, ohne Ausnahme. Ein bei sichtbarer App gestarteter location-FGS erfüllt das laut Regeltext. Ob TTS, das im Prozess der Engine abspielt, der App zugerechnet wird: nicht belegt. Test: `adb shell cmd audio set-enable-hardening throw`. DAC/about/versions/17/changes/bg-audio

### 4.3 Standort-Button

Optional, für einmaligen genauen Standort ohne Dialog. Berechtigung `USE_LOCATION_BUTTON`. Jetpack `androidx.core.locationbutton:locationbutton-compose` nur **1.0.0-alpha01**, unter API 37 fällt es auf den normalen Dialog zurück. Für Navigation nutzlos als Ersatz: Freigabe gilt nur für die aktuelle Sitzung. Weglassen. DAC/about/versions/17/release-notes · DAC/jetpack/androidx/releases/core-locationbutton

### 4.4 ACCESS_LOCAL_NETWORK und Tailnet

- Ab targetSdk 37 ist LAN-Zugriff ohne die Laufzeitberechtigung `ACCESS_LOCAL_NETWORK` (Gruppe NEARBY_DEVICES) gesperrt; TCP läuft dann typischerweise in ein Timeout, UDP liefert EPERM. Mit targetSdk 36 implizit erlaubt. DAC/privacy-and-security/local-network-permission
- 100.64.0.0/10 steht in `IPV4_LOCAL_PREFIXES`. AOSP-Conn/staticlibs/framework/com/android/net/module/util/NetworkStackConstants.java
- **Trotzdem ist normaler Tailnet-Zugriff nach Quelltext nicht betroffen:** Gesperrt wird pro Interface nur das Präfix der *eigenen* Adresse. Routen kommen nur bei Netzen mit Gateway hinzu, für VPNs heißt es ausdrücklich „assume that nothing is local except the subnets corresponding to local IP addresses“. AOSP-Conn/service/src/com/android/server/ConnectivityService.java (`getEffectiveLocalPrefixes`, `getLocalNetworkPrefixes`). Tailscale vergibt eine eigene IPv4/32 und IPv6/128: https://github.com/tailscale/tailscale/blob/main/wgengine/router/router.go
- Das ist eine Ableitung, keine dokumentierte Zusage; am Gerät testen. Wahrscheinlich betroffen wäre Zugriff über eine echte WLAN-Adresse (192.168.x) des Servers. Plan: Berechtigung **nicht** anfordern, Server nur über Tailnet-Namen/HTTPS ansprechen, Timeout sauber melden.

### 4.5 Weitere Pflichten bei targetSdk 36/37

- **Edge-to-edge** ab targetSdk 36 nicht mehr abschaltbar; **Predictive Back** ist an, `onBackPressed` wird nicht mehr aufgerufen. DAC/about/versions/16/behavior-changes-16
- **Ab sw600dp** werden `screenOrientation`, `resizeableActivity` und Seitenverhältnis ignoriert; das Opt-out entfällt mit targetSdk 37. Auf Telefonen unter 600 dp gilt Hochformat-Sperre weiter. DAC/about/versions/17/behavior-changes-17
- **Native Bibliotheken:** Per `System.load()` geladene Dateien müssen schreibgeschützt sein, sonst `UnsatisfiedLinkError`. `static final`-Felder sind auch über JNI (`SetStaticLongField`) unveränderlich, Versuch = Absturz. Für den Rust-Kern: normal im APK ausliefern. Gleiche Quelle
- **Speicherlimits pro App** abhängig vom RAM, unabhängig vom targetSdk, aber nicht auf jedem Gerät aktiv (prüfen/simulieren: `adb shell am memory-limiter status|manual <pid> <MB>`). Beenden zeigt sich in `ApplicationExitInfo`: auf 37.0/37.1 `REASON_OTHER` mit „MemoryLimiter:AnonSwap“ in der Beschreibung, ab 37.2 `REASON_MEMORY_LIMITER` (17). Relevant für große Routinggraphen; begrenzt wird per cgroup v2. Über `memory.high` (90 % des Limits) verwirft der Kernel zuerst saubere Dateiseiten und lagert anonymen Speicher aus; die App wird dabei gebremst, beendet wird sie erst, wenn sie weiter allokiert oder der Swap voll ist. Ein nur lesend gemappter Graph kann also nachgeladen werden müssen, ist aber die unkritische Speicherart; große Heap-Kopien vermeiden (Folgerung). **Während der Navigation bei Bildschirm aus gilt das strengere Limit „not visible“** (Prozesszustand FOREGROUND_SERVICE), im AOSP-Beispiel für 12 GB RAM 4 GiB statt 8 GiB. https://source.android.com/docs/core/perf/memory-limiter Start auf Pixel, weitere Hersteller „over the coming year“: https://android-developers.googleblog.com/2026/08/app-broader-memory-limits.html DAC/about/versions/17/behavior-changes-all
- **Widgets:** Bitmaps über 6 × Breite × Höhe Byte führen bei targetSdk 37 zu `IllegalArgumentException`. DAC/about/versions/17/behavior-changes-17
- Certificate Transparency ist bei targetSdk 37 standardmäßig an. Gleiche Quelle. Folge für private CA: nicht belegt.

**Entscheidung targetSdk:** 37 ist machbar. Wer die LAN- und Audio-Verschärfung vermeiden will, kann privat zunächst mit targetSdk 36 und compileSdk 37 starten.

## 5. Sprache, Audio, Haptik, Standortquelle

### 5.1 TextToSpeech offline

- Manifest: `<queries><intent><action android:name="android.intent.action.TTS_SERVICE"/></intent></queries>`. DAC/reference/android/speech/tts/TextToSpeech
- Offline-Stimme wählen: `tts.voices.filter { it.locale.language == "de" && !it.isNetworkConnectionRequired && TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features }`. Ist nichts da: `Engine.ACTION_INSTALL_TTS_DATA` anbieten und auf Vibration/Ton zurückfallen. Welche Engine auf dem Gerät liegt, ist offen: nicht belegt. DAC/reference/android/speech/tts/Voice

### 5.2 Audiofokus

`AudioFocusRequest.Builder(AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)` mit denselben `AudioAttributes` wie `tts.setAudioAttributes(...)`: `USAGE_ASSISTANCE_NAVIGATION_GUIDANCE` + `CONTENT_TYPE_SPEECH`. Fokus nach `onDone`/`onError` abgeben. Musik duckt das System seit Android 8 selbst; laufende Sprache (Podcast) wird nicht geduckt, solche Apps sollen pausieren. DAC/media/optimize/audio-focus; Konstanten aus android.jar 37.0

### 5.3 Haptik

| API | ab | Rückfall ohne Hardware |
|---|---|---|
| `VibrationEffect.startComposition()` | 30 (LOW_TICK, SPIN, THUD ab 31) | keiner: **ein** nicht unterstütztes Primitive und nichts vibriert → `areAllPrimitivesSupported(...)` |
| `BasicEnvelopeBuilder` (`addControlPoint(intensity, sharpness, ms)`) | 36 | `vibrator.areEnvelopeEffectsSupported()` prüfen; letzter Punkt muss Intensität 0 haben |
| `WaveformEnvelopeBuilder` (`addControlPoint(amplitude, Hz, ms)`) | 36 | keiner |
| `VibrationEffect.Builder` mit Presets | **37.2** laut API-Referenz (DAC/reference/android/os/VibrationEffect.Builder); der Leitfaden schreibt irreführend „Android 16 (26Q4)“ | automatisch (nicht bei WaveformEnvelope); in android.jar 37.0 nicht enthalten. Für uns nicht nutzbar: bräuchte compileSdk 37.2 und AGP 9.4 |

- Unterscheidbar wird es durch Rhythmus: Pausen ab 50 ms, Stärkeverhältnis ab 1,4, höchstens drei Stufen (0,5/0,7/1,0). DAC/develop/ui/views/haptics/custom-haptic-effects
- Vorschlag (eigene Setzung, am Gerät im Rucksack/am Lenker prüfen): links = 1 langer Puls, rechts = 2 kurze, Achtung/falsch = 3 schnelle, Ziel = ansteigend. Als `createWaveform(timings, amplitudes, -1)` funktioniert das überall; Composition nur als Verfeinerung.
- Aus dem FGS mit `VibrationAttributes` abspielen; welche Usage bei „Nicht stören“ durchkommt, ist gerätespezifisch: nicht belegt.

Die Aufrufe aus 5.1–5.4 (Stimmenfilter, AudioFocusRequest, BasicEnvelopeBuilder, LocationManagerCompat) sind im Probe-Projekt übersetzt (Build), nicht ausgeführt.

### 5.4 Standort ohne Google Play Services

- `LocationManager.FUSED_PROVIDER` ab API 31, „may combine inputs from several other location providers“; vorhanden nur, wenn `hasProvider(FUSED_PROVIDER)`. DAC/reference/android/location/LocationManager
- Den Fused-Provider stellt das System über ein konfigurierbares Paket; fehlt es, protokolliert AOSP „no fused location provider found“. AOSP-Base/services/core/java/com/android/server/location/LocationManagerService.java. Welches Paket Nothing nutzt: nicht belegt.
- Empfehlung: keine play-services-location-Abhängigkeit. minSdk 31, `LocationManagerCompat.requestLocationUpdates(lm, provider, LocationRequestCompat.Builder(1000).setQuality(QUALITY_HIGH_ACCURACY).build(), executor, listener)`; Provider = FUSED wenn vorhanden, sonst `GPS_PROVIDER`. Ob FUSED ohne Netz auf einem bestimmten Gerät schlechter ist als GPS: nicht belegt, daher beide im Debug-Menü vergleichbar machen.

## 6. Nicht geprüft

- Nichts auf einem Gerät oder Emulator ausgeführt; nur gebaut und Quelltext gelesen.
- Weg B (Plattform 37.1 + BOM 2026.12.00) nicht gebaut.
- Room 3 nur als Laufzeit-Abhängigkeit im Build, ohne KSP-Codegen. Benchmark/Baseline-Profile nicht gebaut.

## Gegenprüfung 2026-12-25

Jede Aussage erneut an der Primärquelle geprüft (Maven-Metadaten, POM/AAR/Sources-Jar, AOSP `android17-release`, developer.android.com, kotlinlang.org), alle abgerufen 2026-12-25.

**Geprüft, hält stand**

1. Versionen aus 1.2/1.3 für AGP, Gradle, Kotlin, KSP, Compose-BOM, material3, Navigation 3, Lifecycle, DataStore, Room/Room 3, Glance, WorkManager, core, Benchmark, coroutines, serialization (GM und repo1.maven.org, `maven-metadata.xml`; https://services.gradle.org/versions/current).
2. Compose 1.13.0/1.13.1 verlangt 37.1, Compose 1.12.1, material3 1.5.0 und core 1.20.0 nur 37.0 (`aar-metadata.properties`). BOM 2026.09.00 enthält material3 1.4.0, das explizite `material3:1.5.0` ist also nötig (BOM-POM).
3. AGP 9.3 ↔ Gradle 9.5.0, AGP 9.4/9.5 ↔ Gradle 9.6.0; KGP 2.4.20 offiziell bis AGP 9.3.1; eingebautes KGP 2.2.10 in AGP 9.0–9.5.
4. material3 1.5.0: Status stabil/experimentell der Hauptkomponenten, Emphasized-Falle in `Typography()`, immer helles `MaterialExpressiveTheme`, kein `SplitButton` im Jar (obwohl die Release Notes ihn als Ersatz für `SplitButtonLayout` nennen).
5. Live Updates: alle Bedingungen, 96 dp, 7-Zeichen-Regel, Navigation als passender Fall, OEM-Vorbehalt.
6. Audio-Härtung: FGS-Pflicht für alle, while-in-use ab targetSdk 37, stiller Fehlschlag, `AUDIOFOCUS_REQUEST_FAILED`.
7. LAN-Sperre ab targetSdk 37; Tailnet-Ableitung im AOSP-Quelltext nachvollzogen (nur /32 bzw. /128 der eigenen Adresse landen in der Sperrliste, wenn das VPN keine Route mit Gateway hat).
8. Sticky-Neustart: Die while-in-use-Erlaubnis bleibt im `ServiceRecord` erhalten (ActiveServices.java).
9. targetSdk-Pflichten: Edge-to-edge, sw600dp, `System.load`, `static final`, Widget-Grenze, Certificate Transparency.

**Korrigiert**

- `VibrationEffect.Builder` gibt es erst ab API 37.2, nicht ab Android 16.
- Weg B (compileSdk 37.1) braucht kein neues AGP/Gradle: ab AGP 9.3.1 unterstützt. DSL ergänzt.
- Speicherlimit: Abfrage unterscheidet sich zwischen 37.0/37.1 und 37.2; nicht jedes Gerät setzt Limits. Wie gemappte Dateien behandelt werden, ist dokumentiert (stand als offen in der Datei).
- „Navigation fortsetzen“ soll die Activity öffnen, nicht den Dienst direkt starten (Doku widersprüchlich).
- Slider: `onValueChange` ist Pflichtparameter. Room 3: SupportSQLite-Wrapper existiert. Nothing-Zitat war verkürzt („that support this feature“). Glyph-SDK: `NothingKey`-Eintrag weiter empfohlen.

**Nicht belegbar**

- Verhalten von TTS (fremder Prozess) unter der Audio-Härtung.
- Tailnet-Zugriff ohne `ACCESS_LOCAL_NETWORK` und Sticky-Neustart mit Standort: nur aus dem Quelltext abgeleitet, keine dokumentierte Zusage.
- Zusatzkriterien von Nothing für Live Updates; ob und mit welchen Werten Nothing Speicherlimits aktiviert.

**Nicht nachgeprüft:** Probe-Build, die Signaturlisten in 2.4 im Einzelnen, Datei `LocationManagerService.java`.
