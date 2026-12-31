import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.isFile) {
    FileInputStream(keystorePropertiesFile).use { stream ->
        keystoreProperties.load(stream)
    }
}
val keystoreValues = mapOf(
    "storeFile" to keystoreProperties.getProperty("storeFile"),
    "storePassword" to keystoreProperties.getProperty("storePassword"),
    "keyAlias" to keystoreProperties.getProperty("keyAlias"),
    "keyPassword" to keystoreProperties.getProperty("keyPassword"),
)
val hasReleaseSigning = keystorePropertiesFile.isFile &&
    keystoreValues.values.all { !it.isNullOrBlank() }
val allowDebugSigning = project.findProperty("allowDebugSigning") == "true"

android {
    namespace = "id.my.muzone.not_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "id.my.muzone.not_mobile"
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
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(keystoreValues.getValue("storeFile")!!)
                storePassword = keystoreValues.getValue("storePassword")
                keyAlias = keystoreValues.getValue("keyAlias")
                keyPassword = keystoreValues.getValue("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            } else if (allowDebugSigning) {
                signingConfig = signingConfigs.getByName("debug")
            } else {
                gradle.taskGraph.whenReady {
                    val isReleaseTask = allTasks.any { task ->
                        task.name.contains("Release", ignoreCase = true)
                    }
                    if (isReleaseTask) {
                        throw GradleException(
                            "Missing release signing config in android/key.properties. Pass -PallowDebugSigning=true only for local debug-signed release tests.",
                        )
                    }
                }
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
