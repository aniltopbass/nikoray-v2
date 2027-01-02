import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.nikoray.nikoray"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.nikoray.nikoray"
        minSdk = flutter.minSdkVersion
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName

    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProps.getProperty("keyAlias")
            keyPassword = keystoreProps.getProperty("keyPassword")
            storeFile = keystoreProps.getProperty("storeFile")?.let { file(it) }
            storePassword = keystoreProps.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            // Use the real release key when android/key.properties exists; otherwise fall back
            // to the debug key so CI builds still produce an installable APK.
            signingConfig =
                if (keystoreProps.getProperty("storeFile") != null) {
                    signingConfigs.getByName("release")
                } else {
                    signingConfigs.getByName("debug")
                }
            isMinifyEnabled = false
        }
    }

    // Place prebuilt .so files in jniLibs
    // Directory structure:
    //   android/app/src/main/jniLibs/arm64-v8a/libtun2socks.so
    //   android/app/src/main/jniLibs/arm64-v8a/libv2ray.so
    //   android/app/src/main/jniLibs/armeabi-v7a/libtun2socks.so
    //   android/app/src/main/jniLibs/armeabi-v7a/libv2ray.so
    // Helper engines (libnikotunnel.so, libsingbox.so, libmihomo.so, libnaive.so) are executables: they must be
    // extracted to nativeLibraryDir so the VPN service can start them.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }
    testOptions {
        unitTests.isReturnDefaultValues = true
    }
    sourceSets {
        getByName("main") {
            jniLibs.srcDirs("src/main/jniLibs")
        }
    }
}

dependencies {
    implementation(files("libs/libv2ray.aar"))
    testImplementation("junit:junit:4.13.2")
    // android.jar only has stubs of org.json
    testImplementation("org.json:json:20240303")
}

flutter {
    source = "../.."
}
