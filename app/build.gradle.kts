plugins {
    alias(libs.plugins.android)
    alias(libs.plugins.compose)
    alias(libs.plugins.serialization)
}

android {
    namespace = "io.github.norobb.longcut"
    compileSdk { version = release(37) { minorApiLevel = 2 } }

    defaultConfig {
        applicationId = "io.github.norobb.longcut"
        minSdk = 29
        targetSdk = 37
        versionCode = 1
        versionName = "1.0.0"
        ndk { abiFilters += "arm64-v8a" }
        // Adresse des eigenen Servers nur lokal setzen (~/.gradle/gradle.properties oder -P), nie im Repo.
        buildConfigField("String", "SERVER", "\"${providers.gradleProperty("longcut.server").getOrElse("")}\"")
    }
    buildTypes {
        debug { ndk { abiFilters += "x86_64" } }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    androidResources { generateLocaleConfig = true }
    // Die Auto-Tests laufen unter Robolectric und brauchen Texte und Manifest.
    testOptions { unitTests { isIncludeAndroidResources = true } }
    // Ohne Kompression, damit MapLibre die Schriften direkt lesen kann.
    androidResources { noCompress += "pbf" }
}

kotlin {
    compilerOptions {
        optIn.addAll(
            "androidx.compose.material3.ExperimentalMaterial3Api",
            "androidx.compose.material3.ExperimentalMaterial3ExpressiveApi",
        )
    }
}

dependencies {
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.compose.preview)
    implementation(libs.activity)
    implementation(libs.core)
    implementation(libs.lifecycle)
    implementation(libs.nav3)
    implementation(libs.serialization)
    implementation(libs.coroutines)
    implementation(libs.graphics.shapes)
    implementation(libs.maplibre)
    implementation(libs.car)
    testImplementation(libs.car.testing)
    testImplementation(libs.robolectric)
    debugImplementation(libs.compose.tooling)
    testImplementation(libs.junit)
}
