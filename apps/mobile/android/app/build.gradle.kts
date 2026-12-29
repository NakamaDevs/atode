plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.nakamadevs.atode"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The owner's final app ID (2026-12-14), the same on iOS, for Play
        // and TestFlight. 0.1.0 used the provisional dev.nakamadevs.atode.
        applicationId = "com.nakamadevs.atode"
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
        // The host of the App Link of the GitHub sign-in (GH-22). Only the
        // local test build of mobile:e2e:sign-in names another host.
        manifestPlaceholders["appLinkHost"] =
            providers.gradleProperty("appLinkHost").getOrElse("atode.nakamadevs.com")
    }

    // GH67-AC1: the upload key comes from the environment, never from the
    // repository. With no keystore, the release keeps the debug key, so the
    // APK of the GitHub release does not change. A keystore with no
    // password stops the build.
    val uploadKeystore = System.getenv("ATODE_ANDROID_KEYSTORE")?.takeIf { it.isNotEmpty() }
    signingConfigs {
        if (uploadKeystore != null) {
            val password = System.getenv("ATODE_ANDROID_KEYSTORE_PASSWORD")?.takeIf { it.isNotEmpty() }
                ?: throw GradleException("Set ATODE_ANDROID_KEYSTORE_PASSWORD for ATODE_ANDROID_KEYSTORE.")
            create("upload") {
                storeFile = file(uploadKeystore)
                storeType = "PKCS12"
                storePassword = password
                keyAlias = "upload"
                keyPassword = password
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// The passkey sheet and the sign-in browser (GH-22). Android 13 and earlier
// get the passkeys through Google Play services.
dependencies {
    implementation("androidx.browser:browser:1.10.0")
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
}

flutter {
    source = "../.."
}
