// SparkRun 갤럭시 워치(Wear OS) 컴패니언 앱 — 독립 Gradle 프로젝트 (v1.9.0)
plugins {
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.4.20" apply false
}

subprojects {
    // 폰 앱(android/build.gradle.kts)과 같이 릴리스 lint 분석은 건너뛴다.
    // (AGP 9.3.1 lint가 JDK 17에서 실패하는 사례가 있고, 빌드 산출물에 필요 없다)
    tasks.configureEach {
        if (name.startsWith("lint")) {
            enabled = false
        }
    }
}
