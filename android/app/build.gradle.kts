import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kunci rilis dibaca dari android/key.properties (tidak masuk git, lihat PANDUAN-INSTAL.md).
// Jika belum ada, APK rilis ditandatangani kunci debug supaya tetap bisa dipasang untuk uji.
val kunciRilis = Properties().apply {
    val berkas = rootProject.file("key.properties")
    if (berkas.exists()) berkas.inputStream().use { load(it) }
}

android {
    namespace = "id.takar.takar"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "id.takar.takar"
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
        if (kunciRilis.containsKey("storeFile")) {
            create("rilis") {
                storeFile = file(kunciRilis.getProperty("storeFile"))
                storePassword = kunciRilis.getProperty("storePassword")
                keyAlias = kunciRilis.getProperty("keyAlias")
                keyPassword = kunciRilis.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("rilis")
                ?: signingConfigs.getByName("debug")
        }
    }
}

// Build rilis tanpa kunci rilis DITOLAK, supaya APK/AAB berkunci debug tidak sampai
// tersebar (APK berkunci debug tidak bisa diperbarui oleh versi Play Store, dan AAB-nya
// ditolak Play Console). Untuk APK uji pribadi, izinkan kunci debug secara sadar:
//   $env:TAKAR_KUNCI_DEBUG="1"; flutter build apk --release --split-per-abi
// AAB (bundleRelease) selalu wajib kunci rilis.
gradle.taskGraph.whenReady {
    if (kunciRilis.containsKey("storeFile")) return@whenReady
    val rilis = allTasks.filter {
        it.project == project &&
            (it.name.startsWith("assemble") || it.name.startsWith("bundle")) &&
            it.name.endsWith("Release")
    }
    if (rilis.isEmpty()) return@whenReady
    val izinDebug = System.getenv("TAKAR_KUNCI_DEBUG") == "1"
    if (rilis.any { it.name.startsWith("bundle") } || !izinDebug) {
        throw GradleException(
            "Kunci rilis belum diatur: android/key.properties tidak ada (lihat PANDUAN-INSTAL.md " +
                "bagian 6). Untuk APK uji pribadi berkunci debug, set TAKAR_KUNCI_DEBUG=1 dulu."
        )
    }
    logger.warn("PERINGATAN: APK rilis ditandatangani kunci DEBUG (TAKAR_KUNCI_DEBUG=1). Jangan dibagikan.")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
