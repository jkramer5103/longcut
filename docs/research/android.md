# Android stack for Umweg

All sources accessed on **2026-12-25**. “Source” = read myself in the sources jar/AOSP, “Build” = actually built with a throwaway project, “not verified” = no source found.

Short URLs: `GM` = https://dl.google.com/dl/android/maven2 · `DAC` = https://developer.android.com · `AOSP-Conn` = https://android.googlesource.com/platform/packages/modules/Connectivity/+/refs/heads/android17-release · `AOSP-Base` = https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android17-release

## 1. Versions and toolchain

### 1.1 Built, working combination

Build (`:app:assembleRelease` with R8, compileSdk 37, targetSdk 37, minSdk 31, signed APK 2.0 MB): **Gradle 9.5.0 + AGP 9.3.3 + Kotlin 2.4.20 + JDK 17**, `compose-bom:2026.09.00` plus **explicitly `material3:1.5.0`**, other libraries as in the table (except Benchmark, which was not in the trial project). With JDK 21, `compileDebugKotlin` ran.

**Stumbling block:** the newest BOM 2026.12.00 (Compose 1.13.1) and also 2026.11.01 (1.13.0) **do not build with the locally installed platform `android-37.0`**. The AARs `ui`, `foundation`, `foundation-layout` and `animation` carry `minCompileSdk=37, minCompileMinorSdk=1`, `checkAarMetadata` aborts (Build; `aar-metadata.properties` in the AARs, GM). Two ways:

| Way | Effort | Status |
|---|---|---|
| A: BOM 2026.09.00 (Compose 1.12.1) + `material3:1.5.0` | none; according to the POM material3 1.5.0 only requires Compose 1.12.0 | built |
| B: `sdkmanager "platforms;android-37.1"` (67.5 MB, stable channel), then BOM 2026.12.00 | download, `compileSdk { version = release(37) { minorApiLevel = 1 } }` (DAC/build); AGP at least 9.3.1, so the existing 9.3.3 with Gradle 9.5.0 is enough | not built (download limit) |

Sources: GM/androidx/compose/material3/material3-android/1.5.0/material3-android-1.5.0.pom · https://dl.google.com/android/repository/repository2-3.xml (37.2 is stable there too; 37.2 requires AGP 9.4.0 and thus Gradle 9.6.0) · minimum AGP per API level: DAC/build/releases/about-agp

### 1.2 AGP / Gradle / Kotlin

| AGP | Minimum Gradle | Note |
|---|---|---|
| 9.3.x (latest 9.3.3) | 9.5.0 | matches the local Gradle; max. API 37 according to the release notes, according to the AGP table also 37.1 from 9.3.1; JDK 17 |
| 9.4.x, 9.5.x (latest stable 9.5.3) | 9.6.0 | would need a newer Gradle (currently 9.9.4) |

- Kotlin Gradle plugin 2.4.20/2.4.21: fully supports Gradle 7.6.3–9.7.0, AGP 8.5.2–9.3.1. AGP 9.3.3 is slightly above that but builds (Build). KGP 2.5.0: Gradle 8.14–9.8.1, AGP 8.8.2–9.4.1. https://kotlinlang.org/docs/gradle-configure-project.html
- Kotlin stable: 2.5.0, alongside 2.4.21. https://repo1.maven.org/maven2/org/jetbrains/kotlin/kotlin-gradle-plugin/maven-metadata.xml
- AGP table: DAC/build/releases/about-agp · DAC/build/releases/agp-9-3-0-release-notes · Gradle: https://services.gradle.org/versions/current
- **AGP 9 has Kotlin built in:** omit `org.jetbrains.kotlin.android`. AGP 9.0–9.5 ships KGP 2.2.10; set the desired version in the root via `buildscript { dependencies { classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.4.20") } }`. Keep applying `org.jetbrains.kotlin.plugin.compose` and `.serialization` as usual. kapt is incompatible, so KSP. DAC/build/migrate-to-built-in-kotlin + Build
- ARM server: `-Pandroid.aapt2FromMavenOverride=$HOME/opt/android-sdk/build-tools/37.0.0/aapt2` (also so in `~/opt/outify-build.sh`). Build

### 1.3 Libraries

Source per row: `GM/<group>/<artifact>/maven-metadata.xml`; minCompileSdk from the AAR.

| Artifact | Stable | Newer pre-release | minCompileSdk |
|---|---|---|---|
| androidx.compose:compose-bom | 2026.12.00 (→ way A: 2026.09.00) | – | – |
| compose ui/foundation/animation | 1.13.1 (way A: 1.12.1) | 1.14.0-alpha03 | 37.1 (1.12.1: 37.0) |
| compose.material3:material3 | **1.5.0** (18.11.2026) | 1.6.0-alpha03 | 37.0 |
| material3-adaptive-navigation-suite | 1.5.0 | 1.6.0-alpha03 | – |
| material3.adaptive:adaptive, adaptive-navigation3 | 1.3.0 | 1.4.0-alpha03 | 37.0 |
| activity-compose | 1.13.1 | 1.14.0-alpha03 | 36 |
| navigation3-runtime / -ui | **1.2.2** | 1.3.0-alpha07 | 36 |
| navigation-compose (Nav2) | 2.10.2 | – | 37.0 |
| navigationevent | 1.2.0 | – | – |
| lifecycle-* (incl. lifecycle-service, lifecycle-viewmodel-navigation3) | 2.11.1 | 2.12.0-rc01 | 37.0 |
| datastore-preferences | 1.3.0 | 1.4.0-alpha01 | 34 |
| room (`androidx.room`) | 2.8.5 | – | – |
| room3 (`androidx.room3`) | 3.0.3 | 3.1.0-rc01 | 34 |
| glance-appwidget, glance-material3 | 1.2.0 | 1.3.0-alpha02 | 35 |
| work-runtime | 2.12.0 | – | 35 |
| core, core-ktx | 1.20.0 (16.12.2026) | – | 37.0 |
| core-splashscreen | 1.2.0 | – | – |
| graphics-shapes | 1.1.0 | – | 34 |
| benchmark-macro-junit4, baselineprofile plugin | 1.5.0 | 1.6.0-alpha04 | 34 |
| profileinstaller | 1.4.1 | – | – |
| material-icons-core/-extended | 1.7.8, unchanged since 02/2025 | – | – |
| kotlinx-coroutines-android / kotlinx-serialization-json | 1.11.0 / 1.13.0 | 1.12.0-rc01 / – | – |
| KSP | 2.3.16 | – | – |

The highest `minSdk` of these artifacts is 24.

- **Room 3** is a separate package: KMP, coroutines only, Kotlin codegen only, **KSP mandatory**, no SupportSQLite (except via the transitional wrapper `room3-sqlite-wrapper`). FTS5 via `@Fts5` in addition. DAC/jetpack/androidx/releases/room3
- **Navigation 3** is stable and sufficient here (Build):

```kotlin
@Serializable data object Home : NavKey
@Serializable data class Tour(val id: Long) : NavKey
val bs = rememberNavBackStack(Home)                      // NavBackStack<NavKey>
NavDisplay(
    backStack = bs, onBack = { bs.removeLastOrNull() },
    entryDecorators = listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberViewModelStoreNavEntryDecorator()),
    entryProvider = entryProvider { entry<Home> { /* bs.add(Tour(1)) */ }; entry<Tour> { key -> /* key.id */ } },
)
// further parameters: sceneStrategies, sceneDecoratorStrategies, sharedTransitionScope, sizeTransform,
// transitionSpec, popTransitionSpec, predictivePopTransitionSpec
```

Two columns on large displays: `rememberListDetailSceneStrategy()` from adaptive-navigation3 (`@ExperimentalMaterial3AdaptiveApi`) in `sceneStrategies`; entries with `metadata = ListDetailSceneStrategy.listPane()/detailPane()` (Source).

## 2. Material 3 Expressive in material3 1.5.0

Source: GM/androidx/compose/material3/material3-android/1.5.0/material3-android-1.5.0-sources.jar (Source), release notes: DAC/jetpack/androidx/releases/compose-material3

### 2.1 Status

| API | Status in 1.5.0 |
|---|---|
| MaterialExpressiveTheme, MotionScheme.standard/expressive, expressiveLightColorScheme | stable |
| Typography `*Emphasized`, Shapes `largeIncreased/extraLargeIncreased/extraExtraLarge` | stable |
| ButtonGroup, Connected ButtonGroup (shapes in ButtonGroupDefaults) | stable |
| ToggleButton, Elevated-/FilledTonal-/OutlinedToggleButton | stable |
| SplitButtonLayout + SplitButtonDefaults | stable |
| Button/IconButton with `shapes` (morph on press), sizes XS–XL | stable |
| Horizontal-/VerticalFloatingToolbar (with and without FAB) | stable |
| FloatingActionButtonMenu, ToggleFloatingActionButton, Medium-/Small-/LargeExtended-FAB | stable |
| Linear-/CircularWavyProgressIndicator | stable |
| WideNavigationRail, ModalWideNavigationRail, ShortNavigationBar | stable |
| ListItem (interactive), SegmentedListItem | stable |
| Slider/VerticalSlider/RangeSlider with State, CenteredTrack | stable |
| SearchBar with SearchBarState, ExpandedFullScreen*/ExpandedDocked* | stable |
| DropdownMenuPopup/-Group, Selectable-/CheckableDropdownMenuItem | stable |
| TopAppBar with subtitle, Medium-/LargeFlexibleTopAppBar, FlexibleBottomAppBar | stable |
| PullToRefreshBox | stable |
| **LoadingIndicator, ContainedLoadingIndicator, LoadingIndicatorDefaults, PullToRefreshDefaults.LoadingIndicator** | `@ExperimentalMaterial3ExpressiveApi` |
| **MaterialShapes, `RoundedPolygon.toShape/toPath`, `Morph.toPath`** | `@ExperimentalMaterial3ExpressiveApi` |
| **BottomSheet, ModalBottomSheet, BottomSheetScaffold, SheetState, rememberBottomSheetState** | `@ExperimentalMaterial3Api` |
| **AppBarWithSearch, Tooltips, Carousel-Parallax, ComposeMaterial3Flags** | `@ExperimentalMaterial3Api` |

So only two opt-ins are needed, project-wide: `kotlin { compilerOptions { optIn.addAll("androidx.compose.material3.ExperimentalMaterial3Api", "androidx.compose.material3.ExperimentalMaterial3ExpressiveApi") } }`.

### 2.2 Traps (all checked in the source)

1. **`Typography()` does not deliver real Emphasized styles in 1.5.0.** The parameterless call ends up in the 15-parameter constructor, which sets `displayLargeEmphasized = displayLarge` and so on (the bytecode of the trial build confirms this). This also applies to the default value in `MaterialExpressiveTheme`. Remedy: **`Typography(fontFamily = FontFamily.Default)`** (or an own font). This constructor fills the Emphasized styles from the tokens. Google only changes the behaviour in 1.6.0-alpha03.
2. **`MaterialExpressiveTheme` without `colorScheme` is always light** (`expressiveLightColorScheme()`). There is no expressive dark variant: pass `darkColorScheme()` or `dynamicDarkColorScheme(context)`.
3. **Slider: `onValueChange` must set the state itself:** `Slider(state = s, onValueChange = { s.value = it })`. `onValueChange` is mandatory in the public version (the one with a `null` default is only `HIDDEN` for binary compatibility); the component does not write the value itself. The example in the release notes (“optional side effects”) is misleading.
4. **Names in the release notes are partly wrong.** In the jar they are called `SplitButtonLayout` (no `SplitButton`), `LinearWavyProgressIndicator`, `CircularWavyProgressIndicator`.
5. **ButtonGroup is a DSL, not a Row slot:** `clickableItem`, `toggleableItem`, `customItem`. `overflowIndicator` is mandatory. In `customItem`, `Modifier.animateWidth(interactionSource)` needs the same `MutableInteractionSource` as the button.
6. **Connected ButtonGroup is not a component of its own**, but `Row(Arrangement.spacedBy(ButtonGroupDefaults.ConnectedSpaceBetween))` with `ToggleButton` and `connectedLeading/Middle/TrailingButtonShapes()`.
7. **Sheets:** `rememberModalBottomSheetState` is deprecated, use `rememberBottomSheetState(initialValue, enabledValues)` instead. `PartiallyExpanded` is no longer removed automatically; whoever does not want it leaves it out of `enabledValues`.
8. **ListItem:** the version with `headlineContent` is deprecated; the title is now the last lambda.
9. `ButtonGroupMenuState` does not survive a configuration change in 1.5.0 (fixed in 1.6.0-alpha02).

### 2.3 Verified pattern (Build)

```kotlin
MaterialExpressiveTheme(
    colorScheme = if (dark) darkColorScheme() else expressiveLightColorScheme(),
    motionScheme = MotionScheme.expressive(),
    typography = Typography(fontFamily = FontFamily.Default),   // see trap 1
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
    leadingButton = { SplitButtonDefaults.LeadingButton(onClick = {}) { Text("Go") } },
    trailingButton = { SplitButtonDefaults.TrailingButton(checked = open, onCheckedChange = { open = it }) { Icon(…) } })
HorizontalFloatingToolbar(expanded = true, colors = FloatingToolbarDefaults.vibrantFloatingToolbarColors(),
    floatingActionButton = { FloatingToolbarDefaults.VibrantFloatingActionButton(onClick = {}) { Icon(…) } }) { … }
FloatingActionButtonMenu(expanded = open,
    button = { ToggleFloatingActionButton(checked = open, onCheckedChange = { open = it }) { /* checkedProgress: Float */ } }) {
    FloatingActionButtonMenuItem(onClick = {}, text = { Text("…") }, icon = { … }) }
Column(verticalArrangement = Arrangement.spacedBy(ListItemDefaults.SegmentedGap)) {
    SegmentedListItem(onClick = {}, shapes = ListItemDefaults.segmentedShapes(index = 0, count = n)) { Text("Title") } }
val s = rememberSliderState(.5f, trackRange = 0f..1f)
Slider(state = s, onValueChange = { s.value = it }, track = { SliderDefaults.CenteredTrack(it) })
val sb = rememberSearchBarState(); val tf = rememberTextFieldState()
val input = @Composable { SearchBarDefaults.InputField(textFieldState = tf, searchBarState = sb, onSearch = {}) }
SearchBar(state = sb, inputField = input)
ExpandedFullScreenContainedSearchBar(state = sb, inputField = input) { /* results */ }
BottomSheetScaffold(sheetContent = { … }, sheetPeekHeight = 128.dp,
    scaffoldState = rememberBottomSheetScaffoldState(rememberBottomSheetState(
        initialValue = SheetValue.PartiallyExpanded, enabledValues = setOf(SheetValue.PartiallyExpanded, SheetValue.Expanded)))) { pad -> }
ContainedLoadingIndicator(progress = { .3f }, containerShape = MaterialShapes.Cookie9Sided.toShape())
```

### 2.4 Signatures

Pulled automatically from the sources jar. Abbreviations: `@C` = `@Composable`; `@C ()` = `@Composable () -> Unit`; `modifier` = `modifier: Modifier = Modifier`; `interactionSource?` = `interactionSource: MutableInteractionSource? = null`; `(…Color = Unspecified)` = one optional Color parameter per colour role; `[EXPR]`/`[M3API]` = experimental; `vals:` = default constants. Default values with `…Tokens` are internal and only for orientation. Omitted: deprecated/hidden overloads, `*Colors`/`*Elevation` classes, pure colour properties and variants built the same way:

- `ElevatedToggleButton`, `FilledTonalToggleButton`, `OutlinedToggleButton`: parameters like `ToggleButton`, defaults from `<Name>Defaults`.
- `SplitButtonDefaults.Tonal|Outlined|Elevated` + `LeadingButton` / `TrailingButton(checked, …)`: parameters like `LeadingButton`/`TrailingButton`; a TrailingButton with `onClick` exists only filled.
- `ElevatedButton`, `FilledTonalButton`, `OutlinedButton`, `TextButton` and `Filled|FilledTonal|Outlined` + `IconButton`/`IconToggleButton`: like `Button`/`IconButton`; Outlined IconButtons additionally with `border`.
- `IconButtonDefaults`: `shapes(shape?, pressedShape?)`, `toggleableShapes(shape?, pressedShape?, checkedShape?)`, `extraSmall|small|medium|large|extraLargeContainerSize(widthOption = IconButtonWidthOption.Uniform)`.
- `Small|Medium|LargeExtendedFloatingActionButton`: like `ExtendedFloatingActionButton`.
- `Typography(...)`/`copy(...)`: 15 styles plus 15 with the suffix `Emphasized`, e.g. `titleLargeEmphasized`.
- `Shapes(extraSmall, small, medium, large, extraLarge, largeIncreased, extraLargeIncreased, extraExtraLarge)`, all `CornerBasedShape` with defaults from `ShapeDefaults`.
- Enums: `SheetValue { Hidden, Expanded, PartiallyExpanded }`, `SearchBarValue { Collapsed, Expanded }`, `WideNavigationRailValue { Collapsed, Expanded }`, `NavigationItemIconPosition.Top|Start`.
- Expressive springs (damping/stiffness): spatial default 0.8/380, fast 0.6/800, slow 0.8/200; effects default 1.0/1600, fast 1.0/3800, slow 1.0/800.

#### MaterialShapes (experimental)

```kotlin
[EXPR] fun Morph.toPath(progress: Float, path: Path = Path(), startAngle: Int = 0): Path
[EXPR] fun RoundedPolygon.toPath(startAngle: Int = 0): Path
[EXPR] @C fun RoundedPolygon.toShape(startAngle: Int = 0): Shape
// MaterialShapes.<Name>: RoundedPolygon – Morph(a, b) from androidx.graphics.shapes
Circle Square Slanted Arch Fan Arrow SemiCircle Oval Pill Triangle Diamond ClamShell Pentagon Gem Sunny VerySunny
Cookie4Sided Cookie6Sided Cookie7Sided Cookie9Sided Cookie12Sided Ghostish Clover4Leaf Clover8Leaf Burst SoftBurst
Boom SoftBoom Flower Puffy PuffyDiamond PixelCircle PixelTriangle Bun Heart
```

#### Theme and motion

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

#### Buttons and IconButtons with shape morph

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

#### FAB and FAB menu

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

#### LoadingIndicator (experimental)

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

#### BottomSheets (experimental)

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

#### Menus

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

### 3.1 Conditions for promotion

Source: DAC/develop/ui/views/notifications/live-update

- Manifest: `android.permission.POST_PROMOTED_NOTIFICATIONS` (no runtime prompt). The normal `POST_NOTIFICATIONS` dialog is unaffected.
- `setRequestPromotedOngoing(true)`, `setOngoing(true)`, `contentTitle` set.
- Style: standard, BigTextStyle, CallStyle, **ProgressStyle** or MetricStyle (new in API 37).
- Forbidden: RemoteViews, group summary, `setColorized(true)`, channel with `IMPORTANCE_MIN`.
- Active navigation is expressly named as a suitable use case. Do not post Live Updates again that the user has swiped away (`setDeleteIntent`).
- Check: `NotificationManagerCompat.canPostPromotedNotifications()` (below API 36 always `false`), `Notification.hasPromotableCharacteristics()`. Open the setting: `Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS`; catch `ActivityNotFoundException`.
- **Manufacturers may require additional criteria.**

Status chip: icon plus `setShortCriticalText`, at most 96 dp wide; under 7 characters the text is shown in full. `"120 m"` fits.

### 3.2 API

core 1.20.0 contains everything (Source); `NotificationCompat.ProgressStyle` takes effect from API 36, below that normal rendering. Build:

```kotlin
NotificationCompat.Builder(ctx, "nav").setSmallIcon(…).setContentTitle("Turn left").setContentText("in 120 m")
    .setOngoing(true).setOnlyAlertOnce(true).setCategory(NotificationCompat.CATEGORY_NAVIGATION)
    .setRequestPromotedOngoing(true).setShortCriticalText("120 m")
    .setStyle(NotificationCompat.ProgressStyle()
        .setProgressSegments(listOf(Segment(400).setColor(…), Segment(600)))      // sum of the lengths = maximum
        .setProgressPoints(listOf(Point(400).setSemanticStyle(NotificationCompat.SEMANTIC_STYLE_CAUTION)))
        .setProgress(250).setStyledByProgress(true))   // plus setProgressTrackerIcon/StartIcon/EndIcon(IconCompat), setProgressIndeterminate
```

- Semantic colours (`SEMANTIC_STYLE_INFO/SAFE/CAUTION/DANGER`) take effect only from API 37. DAC/about/versions/17/features
- `MetricStyle`: up to 3 metrics, from API 37, e.g. remaining time/remaining distance (core source).

### 3.3 Nothing OS

- Nothing OS 4.0 (Android 16) introduced “Glyph Progress”, coupled to Android 16 Live Updates; Nothing: “no longer limited to specific partnerships”, but also “will begin integrating most apps that support this feature into Glyph Progress”. Whether every third-party app appears automatically is **not verified**. https://9to5google.com/2025/11/21/nothing-begins-android-16-rollout-with-live-updates-in-glyph-redesign-new-features/
- Nothing OS 5.0 (Android 17) names “Refined Live Updates with an enhanced status bar experience for ongoing activities”. https://nothing.community/d/64945
- The Glyph SDK README says nothing about Live Updates. From Android 16 the Glyph SDK no longer needs an API key, but the README strongly advises keeping the `NothingKey` entry in the manifest. https://github.com/Nothing-Developer-Programme/Glyph-Developer-Kit
- Conclusion: use the standard API, check `FLAG_PROMOTED_ONGOING` on the device. Additional criteria by Nothing: not verified.

## 4. Foreground service, location, Android 17

### 4.1 FGS (foreground service) type `location`

- Manifest: `foregroundServiceType="location"`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`; at runtime COARSE or FINE granted and location switched on. DAC/develop/background-work/services/fgs/service-types
- From targetSdk 34 the system checks at creation; from the background there is a `SecurityException`. So start **while an Activity is visible**. Exceptions for while-in-use: interaction with a notification or widget, PendingIntent of *another*, visible app. **The docs contradict each other:** the types page says, without these exceptions, that a location FGS is only possible from the background with `ACCESS_BACKGROUND_LOCATION` (DAC/develop/background-work/services/fgs/service-types). `ACCESS_BACKGROUND_LOCATION` is not needed when starting from the foreground. DAC/develop/background-work/services/fgs/restrictions-bg-start
- `checkSelfPermission` reports GRANTED in the background too, so it is no good as a pre-check; catch the exception (same source).
- The documentation names no time limit for `location` (limits concern, among others, `mediaProcessing`, `shortService`).
- **Restart after process death:** officially only `START_STICKY` in general is described; the behaviour for location FGS is **not documented**. In the Android 17 source the while-in-use permission is kept in the `ServiceRecord`: `setFgsRestrictionLocked` only overwrites denied values; it is reset on `stopForeground`, when the service is stopped and when a service started via `startService` calls its first `startForeground` too late. A sticky restart should therefore get location again. AOSP-Base/services/core/java/com/android/server/am/ActiveServices.java
- Consequence: `START_STICKY` (the intent is then `null`), route state continuously on disk, `startForeground` immediately and in try/catch; on refusal show a normal notification “Resume navigation” whose tap opens the **Activity** (`PendingIntent.getActivity`); that starts the FGS visibly. This is allowed under every reading of the docs, a direct service start from the notification not unambiguously. Do not call `stopForeground` in between during navigation.

### 4.2 Audio hardening in Android 17 (important for announcements)

For all apps on Android 17: sound in the background only with a running FGS (not `shortService`). With targetSdk 37 the FGS must be while-in-use capable. Otherwise playback is muted, `requestAudioFocus` returns `AUDIOFOCUS_REQUEST_FAILED`, without an exception. A location FGS started while the app is visible satisfies this according to the rule text. Whether TTS, which plays in the engine's process, is attributed to the app: not verified. Test: `adb shell cmd audio set-enable-hardening throw`. DAC/about/versions/17/changes/bg-audio

### 4.3 Location button

Optional, for one-off precise location without a dialog. Permission `USE_LOCATION_BUTTON`. Jetpack `androidx.core.locationbutton:locationbutton-compose` only **1.0.0-alpha01**, below API 37 it falls back to the normal dialog. Useless as a replacement for navigation: the grant applies only to the current session. Leave out. DAC/about/versions/17/release-notes · DAC/jetpack/androidx/releases/core-locationbutton

### 4.4 ACCESS_LOCAL_NETWORK and tailnet

- From targetSdk 37, LAN access without the runtime permission `ACCESS_LOCAL_NETWORK` (group NEARBY_DEVICES) is blocked; TCP then typically runs into a timeout, UDP returns EPERM. Implicitly allowed with targetSdk 36. DAC/privacy-and-security/local-network-permission
- 100.64.0.0/10 is in `IPV4_LOCAL_PREFIXES`. AOSP-Conn/staticlibs/framework/com/android/net/module/util/NetworkStackConstants.java
- **Nevertheless, according to the source, normal tailnet access is not affected:** per interface only the prefix of one's *own* address is blocked. Routes are added only for networks with a gateway; for VPNs it says expressly “assume that nothing is local except the subnets corresponding to local IP addresses”. AOSP-Conn/service/src/com/android/server/ConnectivityService.java (`getEffectiveLocalPrefixes`, `getLocalNetworkPrefixes`). Tailscale assigns its own IPv4/32 and IPv6/128: https://github.com/tailscale/tailscale/blob/main/wgengine/router/router.go
- This is an inference, not a documented promise; test on the device. Access via a real Wi-Fi address (192.168.x) of the server would probably be affected. Plan: do **not** request the permission, address the server only via tailnet name/HTTPS, report a timeout cleanly.

### 4.5 Further obligations with targetSdk 36/37

- **Edge-to-edge** can no longer be switched off from targetSdk 36; **Predictive Back** is on, `onBackPressed` is no longer called. DAC/about/versions/16/behavior-changes-16
- **From sw600dp**, `screenOrientation`, `resizeableActivity` and aspect ratio are ignored; the opt-out disappears with targetSdk 37. On phones under 600 dp the portrait lock still applies. DAC/about/versions/17/behavior-changes-17
- **Native libraries:** files loaded via `System.load()` must be read-only, otherwise `UnsatisfiedLinkError`. `static final` fields are immutable even via JNI (`SetStaticLongField`), an attempt = crash. For the Rust core: ship it normally in the APK. Same source
- **Per-app memory limits** depend on RAM, independent of targetSdk, but not active on every device (check/simulate: `adb shell am memory-limiter status|manual <pid> <MB>`). A kill shows in `ApplicationExitInfo`: on 37.0/37.1 `REASON_OTHER` with “MemoryLimiter:AnonSwap” in the description, from 37.2 `REASON_MEMORY_LIMITER` (17). Relevant for large routing graphs; the limit is enforced via cgroup v2. Above `memory.high` (90 % of the limit) the kernel first drops clean file pages and swaps out anonymous memory; the app is slowed down in the process and is only killed if it keeps allocating or swap is full. So a graph mapped read-only may have to be reloaded, but is the uncritical kind of memory; avoid large heap copies (inference). **During navigation with the screen off, the stricter “not visible” limit applies** (process state FOREGROUND_SERVICE), in the AOSP example for 12 GB RAM 4 GiB instead of 8 GiB. https://source.android.com/docs/core/perf/memory-limiter Start on Pixel, further manufacturers “over the coming year”: https://android-developers.googleblog.com/2026/08/app-broader-memory-limits.html DAC/about/versions/17/behavior-changes-all
- **Widgets:** bitmaps above 6 × width × height bytes lead to `IllegalArgumentException` with targetSdk 37. DAC/about/versions/17/behavior-changes-17
- Certificate Transparency is on by default with targetSdk 37. Same source. Consequence for a private CA: not verified.

**targetSdk decision:** 37 is feasible. Whoever wants to avoid the LAN and audio tightening can start privately with targetSdk 36 and compileSdk 37.

## 5. Speech, audio, haptics, location source

### 5.1 TextToSpeech offline

- Manifest: `<queries><intent><action android:name="android.intent.action.TTS_SERVICE"/></intent></queries>`. DAC/reference/android/speech/tts/TextToSpeech
- Choose an offline voice: `tts.voices.filter { it.locale.language == "de" && !it.isNetworkConnectionRequired && TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features }`. If there is none: offer `Engine.ACTION_INSTALL_TTS_DATA` and fall back to vibration/tone. Which engine is on the device is open: not verified. DAC/reference/android/speech/tts/Voice

### 5.2 Audio focus

`AudioFocusRequest.Builder(AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)` with the same `AudioAttributes` as `tts.setAudioAttributes(...)`: `USAGE_ASSISTANCE_NAVIGATION_GUIDANCE` + `CONTENT_TYPE_SPEECH`. Release focus after `onDone`/`onError`. Since Android 8 the system ducks music itself; ongoing speech (podcast) is not ducked, such apps are meant to pause. DAC/media/optimize/audio-focus; constants from android.jar 37.0

### 5.3 Haptics

| API | from | Fallback without hardware |
|---|---|---|
| `VibrationEffect.startComposition()` | 30 (LOW_TICK, SPIN, THUD from 31) | none: **one** unsupported primitive and nothing vibrates → `areAllPrimitivesSupported(...)` |
| `BasicEnvelopeBuilder` (`addControlPoint(intensity, sharpness, ms)`) | 36 | check `vibrator.areEnvelopeEffectsSupported()`; the last point must have intensity 0 |
| `WaveformEnvelopeBuilder` (`addControlPoint(amplitude, Hz, ms)`) | 36 | none |
| `VibrationEffect.Builder` with presets | **37.2** according to the API reference (DAC/reference/android/os/VibrationEffect.Builder); the guide misleadingly writes “Android 16 (26Q4)” | automatic (not with WaveformEnvelope); not contained in android.jar 37.0. Not usable for us: would need compileSdk 37.2 and AGP 9.4 |

- It becomes distinguishable through rhythm: pauses from 50 ms, strength ratio from 1.4, at most three levels (0.5/0.7/1.0). DAC/develop/ui/views/haptics/custom-haptic-effects
- Proposal (own choice, check on the device in a backpack/on the handlebar): left = 1 long pulse, right = 2 short, caution/wrong = 3 fast, destination = rising. As `createWaveform(timings, amplitudes, -1)` this works everywhere; composition only as a refinement.
- Play from the FGS with `VibrationAttributes`; which usage gets through “Do not disturb” is device-specific: not verified.

The calls from 5.1–5.4 (voice filter, AudioFocusRequest, BasicEnvelopeBuilder, LocationManagerCompat) are compiled in the trial project (Build), not executed.

### 5.4 Location without Google Play Services

- `LocationManager.FUSED_PROVIDER` from API 31, “may combine inputs from several other location providers”; present only if `hasProvider(FUSED_PROVIDER)`. DAC/reference/android/location/LocationManager
- The system supplies the fused provider through a configurable package; if it is missing, AOSP logs “no fused location provider found”. AOSP-Base/services/core/java/com/android/server/location/LocationManagerService.java. Which package Nothing uses: not verified.
- Recommendation: no play-services-location dependency. minSdk 31, `LocationManagerCompat.requestLocationUpdates(lm, provider, LocationRequestCompat.Builder(1000).setQuality(QUALITY_HIGH_ACCURACY).build(), executor, listener)`; provider = FUSED if present, otherwise `GPS_PROVIDER`. Whether FUSED without network is worse than GPS on a particular device: not verified, so make both comparable in the debug menu.

## 6. Not checked

- Nothing run on a device or emulator; only built and source read.
- Way B (platform 37.1 + BOM 2026.12.00) not built.
- Room 3 only as a runtime dependency in the build, without KSP codegen. Benchmark/Baseline Profiles not built.

## Cross-check 2026-12-25

Every statement checked again against the primary source (Maven metadata, POM/AAR/sources jar, AOSP `android17-release`, developer.android.com, kotlinlang.org), all accessed 2026-12-25.

**Checked, holds**

1. Versions from 1.2/1.3 for AGP, Gradle, Kotlin, KSP, Compose BOM, material3, Navigation 3, Lifecycle, DataStore, Room/Room 3, Glance, WorkManager, core, Benchmark, coroutines, serialization (GM and repo1.maven.org, `maven-metadata.xml`; https://services.gradle.org/versions/current).
2. Compose 1.13.0/1.13.1 requires 37.1; Compose 1.12.1, material3 1.5.0 and core 1.20.0 only 37.0 (`aar-metadata.properties`). BOM 2026.09.00 contains material3 1.4.0, so the explicit `material3:1.5.0` is needed (BOM POM).
3. AGP 9.3 ↔ Gradle 9.5.0, AGP 9.4/9.5 ↔ Gradle 9.6.0; KGP 2.4.20 officially up to AGP 9.3.1; built-in KGP 2.2.10 in AGP 9.0–9.5.
4. material3 1.5.0: stable/experimental status of the main components, Emphasized trap in `Typography()`, always-light `MaterialExpressiveTheme`, no `SplitButton` in the jar (although the release notes name it as the replacement for `SplitButtonLayout`).
5. Live Updates: all conditions, 96 dp, 7-character rule, navigation as a suitable case, OEM caveat.
6. Audio hardening: FGS obligation for all, while-in-use from targetSdk 37, silent failure, `AUDIOFOCUS_REQUEST_FAILED`.
7. LAN block from targetSdk 37; tailnet inference traced in the AOSP source (only /32 or /128 of the own address end up in the block list if the VPN has no route with a gateway).
8. Sticky restart: the while-in-use permission is kept in the `ServiceRecord` (ActiveServices.java).
9. targetSdk obligations: edge-to-edge, sw600dp, `System.load`, `static final`, widget limit, Certificate Transparency.

**Corrected**

- `VibrationEffect.Builder` exists only from API 37.2, not from Android 16.
- Way B (compileSdk 37.1) needs no new AGP/Gradle: supported from AGP 9.3.1. DSL added.
- Memory limit: the query differs between 37.0/37.1 and 37.2; not every device sets limits. How mapped files are treated is documented (was listed as open in the file).
- “Resume navigation” should open the Activity, not start the service directly (docs contradictory).
- Slider: `onValueChange` is a mandatory parameter. Room 3: a SupportSQLite wrapper exists. The Nothing quote had been shortened (“that support this feature”). Glyph SDK: `NothingKey` entry still recommended.

**Not verifiable**

- Behaviour of TTS (another process) under the audio hardening.
- Tailnet access without `ACCESS_LOCAL_NETWORK` and sticky restart with location: only inferred from the source, no documented promise.
- Additional criteria by Nothing for Live Updates; whether and with which values Nothing enables memory limits.

**Not re-checked:** trial build, the signature lists in 2.4 individually, file `LocationManagerService.java`.
