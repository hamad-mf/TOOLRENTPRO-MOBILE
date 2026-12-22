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

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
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
