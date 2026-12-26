plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.run3d.run3d.wear"
    compileSdk = 36

    defaultConfig {
        // 폰 앱(com.run3d.run3d)과 같은 applicationId 여야 Wear Data Layer(DataClient · MessageClient)가
        // 같은 앱으로 묶여 양방향 통신(/sparkrun/state · /sparkrun/cmd · /sparkrun/hr)이 된다.
        applicationId = "com.run3d.run3d"
        minSdk = 30 // Wear OS 3 (Galaxy Watch 4 이상)
        targetSdk = 36
        versionCode = 10
        versionName = "1.9.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            // 배포용 서명 키가 아직 없어 폰 앱처럼 debug 키로 서명한다.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // compileSdk 36(Flutter 3.50.4 기본)에서 빌드되는 안정 버전으로 맞춘다.
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.9.4")

    // Wear OS Jetpack Compose (원형 화면용 · compose 1.9.0 포함)
    implementation("androidx.wear.compose:compose-material:1.6.1")
    implementation("androidx.wear.compose:compose-foundation:1.6.1")

    // 폰 앱과 Data Layer(DataClient · MessageClient) 양방향 통신
    implementation("com.google.android.gms:play-services-wearable:20.0.1")

    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
}
