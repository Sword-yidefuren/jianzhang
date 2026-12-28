import java.io.File
import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.sword.jianzhang"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.sword.jianzhang"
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
        val keyPropertiesFile = rootProject.file("key.properties")
        if (keyPropertiesFile.exists()) {
            val keyProperties = Properties()
            FileInputStream(keyPropertiesFile).use { keyProperties.load(it) }
            val requiredKeys = listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
            val missingKeys = requiredKeys.filter { keyProperties.getProperty(it).isNullOrBlank() }
            if (missingKeys.isNotEmpty()) {
                throw GradleException(
                    "android/key.properties 缺少或为空的签名字段：${missingKeys.joinToString(", ")}",
                )
            }
            val storeFileProp = keyProperties.getProperty("storeFile").trim()
            val candidateStoreFile = File(storeFileProp)
            create("release") {
                keyAlias = keyProperties.getProperty("keyAlias").trim()
                keyPassword = keyProperties.getProperty("keyPassword").trim()
                storeFile = if (candidateStoreFile.isAbsolute) {
                    candidateStoreFile
                } else {
                    rootProject.file(storeFileProp)
                }
                storePassword = keyProperties.getProperty("storePassword").trim()
            }
        }
    }

    buildTypes {
        release {
            val releaseConfig = signingConfigs.findByName("release")
            signingConfig = releaseConfig ?: signingConfigs.getByName("debug")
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
