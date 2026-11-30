import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.midtrans.midtrans_tariff"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent store identity: never change after the first upload.
        applicationId = "com.midtrans.syriantariff"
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

    // Store signing key: android/key.properties (written by CI from secrets, never committed).
    // Without it the release build is signed with the debug key — fine for testing, not for stores.
    val keyProps = Properties().apply {
        val f = rootProject.file("key.properties")
        if (f.exists()) f.inputStream().use { load(it) }
    }
    // Or from the environment (MT_KEYSTORE_FILE, MT_KEYSTORE_PASSWORD, MT_KEY_ALIAS, MT_KEY_PASSWORD):
    // a local build reads the key in place, without writing the passwords to a file.
    fun key(name: String, env: String): String? = keyProps.getProperty(name) ?: System.getenv(env)
    val hasUploadKey = key("storeFile", "MT_KEYSTORE_FILE") != null

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(key("storeFile", "MT_KEYSTORE_FILE")!!)
                storePassword = key("storePassword", "MT_KEYSTORE_PASSWORD")
                keyAlias = key("keyAlias", "MT_KEY_ALIAS")
                keyPassword = key("keyPassword", "MT_KEY_PASSWORD") ?: key("storePassword", "MT_KEYSTORE_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "upload" else "debug")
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
