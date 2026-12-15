import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningProperties = Properties().apply {
    val propertiesFile = rootProject.file("key.properties")
    if (propertiesFile.isFile) {
        propertiesFile.inputStream().use { load(it) }
    }
}

fun releaseSigningValue(propertyName: String, environmentName: String): String? =
    providers.environmentVariable(environmentName).orNull
        ?.takeIf { it.isNotBlank() }
        ?: releaseSigningProperties.getProperty(propertyName)
            ?.takeIf { it.isNotBlank() }

val releaseStoreFilePath =
    releaseSigningValue("storeFile", "EDEN_RELEASE_STORE_FILE")
val releaseStorePassword =
    releaseSigningValue("storePassword", "EDEN_RELEASE_STORE_PASSWORD")
val releaseKeyAlias = releaseSigningValue("keyAlias", "EDEN_RELEASE_KEY_ALIAS")
val releaseKeyPassword =
    releaseSigningValue("keyPassword", "EDEN_RELEASE_KEY_PASSWORD")
val releaseStoreFile = releaseStoreFilePath?.let { rootProject.file(it) }
val missingReleaseSigningVariables = listOf(
    "EDEN_RELEASE_STORE_FILE" to releaseStoreFilePath,
    "EDEN_RELEASE_STORE_PASSWORD" to releaseStorePassword,
    "EDEN_RELEASE_KEY_ALIAS" to releaseKeyAlias,
    "EDEN_RELEASE_KEY_PASSWORD" to releaseKeyPassword,
).filter { it.second.isNullOrBlank() }.map { it.first }

val validateReleaseSigning = tasks.register("validateReleaseSigning") {
    doLast {
        if (missingReleaseSigningVariables.isNotEmpty()) {
            throw GradleException(
                "Production release signing is not configured. Set " +
                    "${missingReleaseSigningVariables.joinToString()} " +
                    "as environment variables or configure android/key.properties."
            )
        }
        if (releaseStoreFile == null || !releaseStoreFile.isFile) {
            throw GradleException(
                "The production release keystore was not found. Set " +
                    "EDEN_RELEASE_STORE_FILE or storeFile in " +
                    "android/key.properties to an existing keystore."
            )
        }
    }
}

android {
    namespace = "com.example.eden_bible"
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.eden_bible"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (missingReleaseSigningVariables.isEmpty() &&
                releaseStoreFile?.isFile == true
            ) {
                storeFile = releaseStoreFile
                storePassword = requireNotNull(releaseStorePassword)
                keyAlias = requireNotNull(releaseKeyAlias)
                keyPassword = requireNotNull(releaseKeyPassword)
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

tasks.configureEach {
    if (name == "preReleaseBuild" ||
        name == "validateSigningRelease" ||
        name == "assembleRelease" ||
        name == "bundleRelease" ||
        name == "packageRelease"
    ) {
        dependsOn(validateReleaseSigning)
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
