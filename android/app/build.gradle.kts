import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Where the release key is, written by the build scripts. Without it, release
// builds are signed with the debug key and cannot update an installed release.
val signing = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "app.unfurl"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.unfurl"
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["label"] = "@string/app_name"
        // `flutter build apk -P dev=true` makes a build that installs beside
        // the released app, with a library of its own.
        if (project.findProperty("dev") == "true") {
            applicationIdSuffix = ".dev"
            manifestPlaceholders["label"] = "@string/app_name_dev"
        }
    }

    // The reading pages, built by web/build.mjs.
    sourceSets.getByName("main").assets.srcDir("../../web/dist")

    androidResources {
        // Fonts and scripts load faster uncompressed than they save space.
        noCompress += listOf("wasm")
    }

    signingConfigs {
        if (signing.containsKey("storeFile")) {
            create("release") {
                storeFile = file(signing.getProperty("storeFile"))
                storePassword = signing.getProperty("storePassword")
                keyAlias = signing.getProperty("keyAlias")
                keyPassword = signing.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

flutter {
    source = "../.."
}
