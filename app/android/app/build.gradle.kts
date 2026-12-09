import java.util.Properties

// Firma de release (paso 6d): android/key.properties (ignorado por git) solo dice dónde está
// el archivo con el keystore y sus claves, fuera del repositorio:
//     archivo=C:/Users/<usuario>/Documents/VigiaMerma_secretos/firma_android.properties
// Ese archivo tiene storeFile, storePassword, keyAlias y keyPassword. Si no existe, el release
// se firma con la clave de debug (así compila en cualquier PC, pero ese APK no es el oficial).
val firma: Properties? = rootProject.file("key.properties").takeIf { it.exists() }?.let { puntero ->
    val ruta = Properties().apply { puntero.inputStream().use { load(it) } }.getProperty("archivo")
    ruta?.let { file(it) }?.takeIf { it.exists() }?.let { f -> Properties().apply { f.inputStream().use { load(it) } } }
}

plugins {
    id("com.android.application")
    // Notificaciones push (RF-40): configura Firebase con google-services.json
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cl.vigiamerma.vigiamerma"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cl.vigiamerma.vigiamerma"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (firma != null) {
            create("release") {
                storeFile = file(firma.getProperty("storeFile"))
                storePassword = firma.getProperty("storePassword")
                keyAlias = firma.getProperty("keyAlias")
                keyPassword = firma.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (firma != null) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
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
