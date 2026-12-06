plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-plugin-loader")
}

android {
    namespace = "com.mpx.lifestoryapp"
    compileSdk = flutter.compileSdkVersion

    lint {
        abortOnError false
    }

    defaultConfig {
        applicationId = "com.mpx.lifestoryapp"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        release {
            val keyPropertiesFile = rootProject.file("key.properties")
            if (keyPropertiesFile.exists()) {
                val properties = Properties()
                properties.load(keyPropertiesFile.inputStream())
                storeFile = file(properties["storeFile"] ?: "myapp.jks")
                storePassword = properties["storePassword"] ?: ""
                keyAlias = properties["keyAlias"] ?: ""
                keyPassword = properties["keyPassword"] ?: ""
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = false
        }
    }

    sourceSets {
        main.java.srcDirs += "src/main/kotlin"
    }
}

flutter {
    source = "../.."
}