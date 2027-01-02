plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.rustampy.kinolet"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.rustampy.kinolet.tv"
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

    // Kinolet's own key, when the build is given one: every release signed the same, so a new version
    // installs over the old one. Android refuses an update signed with another key.
    val ownKey = System.getenv("KINOLET_KEYSTORE")
    signingConfigs {
        if (ownKey != null && file(ownKey).exists()) {
            create("kinolet") {
                storeFile = file(ownKey)
                storeType = "pkcs12"
                storePassword = System.getenv("KINOLET_KEYSTORE_PASSWORD")
                keyAlias = "kinolet"
                keyPassword = System.getenv("KINOLET_KEYSTORE_PASSWORD")
            }
        }
    }

    // One processor in the APK: the packages bring their libraries for all four, 100 MB a TV never uses.
    System.getenv("KINOLET_ABI")?.let { only ->
        packaging.jniLibs.excludes += listOf("armeabi-v7a", "arm64-v8a", "x86", "x86_64").filter { it != only }.map { "lib/$it/**" }
    }

    buildTypes {
        release {
            // Without the key (a build on a computer of one's own): the debug key, as before.
            signingConfig = signingConfigs.findByName("kinolet") ?: signingConfigs.getByName("debug")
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
