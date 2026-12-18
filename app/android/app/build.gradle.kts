plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Production credentials belong to the release environment, outside OneDrive.
val uploadStore = System.getenv("ATTENDIFY_UPLOAD_STORE")
val uploadAlias = System.getenv("ATTENDIFY_UPLOAD_ALIAS")
val storeSecret = System.getenv("ATTENDIFY_STORE_PASSWORD")
val keySecret = System.getenv("ATTENDIFY_KEY_PASSWORD")
val signingReady = listOf(uploadStore, uploadAlias, storeSecret, keySecret)
    .all { !it.isNullOrBlank() }

android {
    namespace = "org.attendify.attendify"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.attendify.attendify"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signingReady) {
            create("attendifyUpload") {
                storeFile = file(requireNotNull(uploadStore))
                keyAlias = uploadAlias
                storePassword = storeSecret
                keyPassword = keySecret
            }
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("attendifyUpload")
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        check(signingReady) {
            "Release builds require the four ATTENDIFY signing variables. See docs/windows.md."
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
