plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.hedihaji.geshti_kurdistan"
    compileSdk = flutter.compileSdkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.hedihaji.geshti_kurdistan"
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
        ndk {
            abiFilters.clear()
            abiFilters += listOf("arm64-v8a", "armeabi-v7a")
        }
    }

    packaging {
        jniLibs {
            excludes += listOf("lib/x86/**", "lib/x86_64/**")
        }
    }
    signingConfigs {
        // Real release signing comes from environment variables /
        // GitHub Secrets (see docs/RELEASE-SIGNING.md). No keystore
        // or password is ever committed to this repo.
        create("release") {
            val ksPath = System.getenv("ANDROID_KEYSTORE_PATH")
            if (!ksPath.isNullOrBlank()) {
                storeFile = file(ksPath)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }
    buildTypes {
        release {
            // arm64 + 32-bit ARM only (no x86_64 emulator libs):
            // drops ~18 MB so the signed AAB is under 50 MB
            // for Play upload. Real phones are ARM.
            // Use the real key when secrets are present; debug key
            // only as a local/test fallback (never for Play upload).
            // CI sets REQUIRE_RELEASE_SIGNING=true (see
            // docs/android-workflow-for-paste.yml): then a release
            // build FAILS instead of silently debug-signing when the
            // keystore secrets are missing.
            val keystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
            if (System.getenv("REQUIRE_RELEASE_SIGNING") == "true" &&
                (keystorePath.isNullOrBlank() ||
                    System.getenv("ANDROID_KEYSTORE_PASSWORD").isNullOrBlank() ||
                    System.getenv("ANDROID_KEY_ALIAS").isNullOrBlank() ||
                    System.getenv("ANDROID_KEY_PASSWORD").isNullOrBlank())
            ) {
                throw GradleException(
                    "REQUIRE_RELEASE_SIGNING=true but release signing " +
                        "secrets are missing (ANDROID_KEYSTORE_PATH / " +
                        "ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_ALIAS / " +
                        "ANDROID_KEY_PASSWORD). Refusing to produce a " +
                        "debug-signed release build."
                )
            }
            signingConfig =
                if (!keystorePath.isNullOrBlank()) {
                    signingConfigs.getByName("release")
                } else {
                    signingConfigs.getByName("debug")
                }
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
