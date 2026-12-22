import java.io.FileInputStream
import java.util.Properties

// Release (upload) signing: android/key.properties is created by
// Hamad locally (see RELEASE.md) and is gitignored, together with
// the keystore itself. When it is absent (fresh clone, CI,
// staging), release builds fall back to the debug key so they
// still compile -- but a debug-signed bundle must NEVER be
// uploaded to Play; the warning below says so at build time.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    val requiredKeys = listOf(
        "storeFile", "storePassword", "keyAlias", "keyPassword",
    )
    val missingKeys = requiredKeys.filter {
        keystoreProperties.getProperty(it).isNullOrBlank()
    }
    if (missingKeys.isNotEmpty()) {
        throw GradleException(
            "android/key.properties is missing: " +
                missingKeys.joinToString(", ") +
                ". See android/key.properties.example and RELEASE.md.",
        )
    }
} else {
    println(
        "WARNING: android/key.properties not found -- release " +
            "build will be DEBUG-signed and cannot be uploaded " +
            "to Play. See RELEASE.md.",
    )
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // TODO(flutterfire): after `flutterfire configure` generates
    // google-services.json, uncomment the next line (flutterfire
    // may add it automatically):
    // id("com.google.gms.google-services")
}

android {
    namespace = "com.toolrent.shop"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications 22 requires core library
        // desugaring in the app module (even without scheduled
        // notifications); the build fails without this.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.toolrent.shop"
        // Firebase (BoM 34+) requires 24+.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword =
                    keystoreProperties.getProperty("keyPassword")
                storeFile =
                    file(keystoreProperties.getProperty("storeFile"))
                storePassword =
                    keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // No upload keystore on this machine: debug-sign
                // so release builds still compile for testing.
                // Never upload a debug-signed bundle to Play.
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Pair with isCoreLibraryDesugaringEnabled above; version
    // matches flutter_local_notifications 22's own desugar dep.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
