# Run3D — 3D 위성 지도 러닝 기록 뷰어

GPX 러닝 기록과 **Android 헬스 커넥트** 운동 기록(삼성 헬스 · Nike Run Club 등)을 **3D 위성 지도** 위에서 네온 청록 경로로 재생해 주는 **무료 안드로이드 앱**입니다.
회원가입·광고·결제 없이, GPX 파일이나 헬스 커넥트 기록 하나만 있으면 됩니다. 모든 기록은 기기 안에서만 처리되며 어디로도 업로드되지 않습니다.

## 화면 구성

1. **상단 헤더** — `| 2026.12.05 새벽 러닝 · Amazfit T-Rex 3` (GPX의 이름·기기 정보)
2. **HUD 카드 (2행 × 3열)** — 누적 거리(`km`), 현재 페이스(`/km`, 청록 강조), 경과 시간 / 현재 고도(`m`), 케이던스(`spm`), 심박(`bpm`, 붉은색 강조)
3. **3D 위성 지도** — `webview_flutter` + MapLibre GL JS + Esri World Imagery 타일. 55° 틸트, 진행 방향에 맞춘 부드러운 회전·카메라 추적, 빛나는 네온 시안 경로선, 1 km·2 km·3 km… 원형 마커, 현재 위치 삼각형 화살표
4. **듀얼 그래프** — 고도(파란 선 + 반투명 채움)와 페이스(청록 선), 현재 재생 지점 수직선 + 흰 점, 우측 상단 `현재시간 / 전체시간`
5. **컨트롤 바** — 재생/일시정지, 배속 `1x / 2x / 4x / 8x`, `GPX 불러오기`, `헬스 커넥트`, `샘플 러닝 테스트`

> 배속 기준: `1x` = 실제 1초에 러닝 60초 재생 (약 30분 러닝이 1x에서 30초).

## APK 다운로드

빌드는 GitHub Actions가 자동으로 수행합니다 (`main` 브랜치 push 시).

| 방법 | 경로 |
| --- | --- |
| **GitHub Release (권장)** | https://github.com/mobile5318-ship-it/run3d-app/releases/latest/download/run3d-release.apk |
| Actions 아티팩트 | 저장소 **Actions → Build APK → 최신 실행 → Artifacts → `run3d-release-apk`** (`run3d-release.apk`가 든 zip) |

## 설치 방법 (Android 8.0 이상)

1. 위 **Release 링크**를 폰에서 열어 `run3d-release.apk`를 내려받습니다.
2. 알림 또는 파일 앱에서 받은 APK를 탭합니다.
3. "출처를 알 수 없는 앱 설치" 안내가 나오면 **설정 → 보안 → 알 수 없는 앱 설치**에서 브라우저(또는 파일 앱)를 **허용**으로 켜고 다시 탭합니다.
4. **설치 → 열기**. 첫 화면에서 포항 형산강 수변 5 km 샘플 러닝이 자동으로 로드됩니다.

> 서명은 디버그 키를 사용하는 개인용 빌드입니다. Play 스토어 배포용이 아닙니다.

## 사용법

- 앱을 열면 **샘플 러닝**(`assets/sample_run.gpx`, 포항 형산강 수변 5.06 km · 고도 · 심박 · 케이던스 포함)이 바로 준비됩니다.
- **▶ 재생**을 누르면 지도 카메라가 진행 방향을 따라가며 경로가 네온 청록으로 그려지고, HUD와 그래프가 실시간으로 갱신됩니다.
- **배속 1x / 2x / 4x / 8x**로 재생 속도를 바꿀 수 있습니다.
- **GPX 불러오기**로 Amazfit, Garmin, Strava, Samsung Health 등에서 내보낸 `.gpx` 파일을 열 수 있습니다.
- **헬스 커넥트** 버튼을 누르면 헬스 커넥트에 저장된 최근 30일 운동 세션(운동 종류 · 날짜 · 시간 · 거리 · 출처 앱)을 목록으로 불러와, GPX 파일 없이도 선택한 운동의 GPS 경로 · 심박 · 속도 · 거리를 바로 3D로 재생합니다.
- 지도를 손으로 드래그/확대하면 4초간 자동 추적이 잠시 멈춘 뒤 다시 따라갑니다.

### 헬스 커넥트 연동 (v1.1.0)

- Android의 **헬스 커넥트 > 내 건강 앱** 목록에 `Run3D`가 표시됩니다. 여기서 권한을 켜거나 끌 수 있습니다.
- 읽는 항목: `ExerciseSessionRecord`(운동 세션), `ExerciseRoute`(GPS 경로: 위도 · 경도 · 고도), `HeartRateRecord`(심박), `SpeedRecord`(속도), `DistanceRecord`(거리).
- 다른 앱이 기록한 운동의 GPS 경로는 헬스 커넥트가 요구하는 대로 **운동을 선택할 때 한 번 동의**(경로 공유 대화상자)를 받은 뒤 불러옵니다.
- 실내 러닝(트레드밀)처럼 GPS 경로가 없는 운동을 선택하면 3D로 재생할 수 없다는 한국어 안내를 보여 줍니다.
- 헬스 커넥트 미설치/업데이트 필요 시 Play 스토어 안내를 띄웁니다. 권한을 요청하기 전에 앱 안에서 개인정보/권한 안내 다이얼로그를 먼저 보여 줍니다.

### 지원하는 GPX 정보

- `<trkpt lat lon>` / `<ele>` / `<time>`
- 확장 태그: `<gpxtpx:hr>`(심박), `<gpxtpx:cad>`(케이던스, spm) — Garmin TrackPointExtension 형식
- 제목·기기: `<metadata><name>`, `<trk><name>`, 루트 `creator` (없으면 파일 이름 사용)
- 타임스탬프가 없는 파일은 6:00/km 속도로 가정해 재생합니다.

## 요구 사항과 개인정보

- **인터넷 연결 필요**: 위성 지도 타일(Esri World Imagery)과 MapLibre GL JS(CDN)를 불러옵니다. 오프라인이면 지도 대신 안내 문구가 표시되고, GPX 파싱·그래프는 그대로 동작합니다.
- **권한**: 인터넷 · 네트워크 상태 확인, 그리고 사용자가 `헬스 커넥트` 버튼으로 불러올 때만 헬스 커넥트 읽기 권한(운동 세션 · GPS 경로 · 심박 · 속도 · 거리)을 요청합니다. 위치 권한은 요청하지 않습니다.
- **개인정보**: GPX 파일과 헬스 커넥트 기록은 기기 밖으로 전송·저장되지 않으며, 선택한 운동을 화면에 그릴 때만 사용합니다. 헬스 커넥트 권한 화면의 '개인정보 처리방침' 링크로 앱의 권한 안내 화면이 열립니다.

## 기술 스택

| 항목 | 사용 |
| --- | --- |
| 프레임워크 | Flutter (Dart 3, Material 3, `material_ui`) |
| 지도 | `webview_flutter` + MapLibre GL JS 4.7.1 + Esri World Imagery |
| GPX 파싱 | `xml` (GPX 1.0/1.1, TrackPointExtension) |
| 파일 선택 | `file_picker` |
| 그래프 | Flutter `CustomPainter` (고도 채움 + 페이스 라인) |
| 날짜 | `intl` |
| Android | `minSdk 26` (Android 8.0), `compileSdk = flutter.compileSdkVersion` (36), Java 17 |
| 헬스 커넥트 | `androidx.health.connect:connect-client:1.1.0` + Kotlin `MethodChannel` (Java/Kotlin 네이티브) |
| CI/CD | GitHub Actions — `build-apk.yml` (Flutter 3.50.4, Java 17) |

## 프로젝트 구조

```
run3d/
├─ .github/workflows/build-apk.yml   # push 시 APK 빌드·아티팩트 업로드·Release 첨부
├─ android/                          # 표준 Flutter Android 프로젝트 (INTERNET · 헬스 커넥트 권한, minSdk 26)
│  └─ app/src/main/kotlin/com/run3d/run3d/
│     ├─ MainActivity.kt             # MethodChannel · 권한 요청 · 경로 동의 ActivityResult
│     └─ HealthConnectRepository.kt  # 헬스 커넥트 세션 · 경로 · 심박 · 속도 · 거리 읽기
├─ assets/
│  ├─ map.html                       # MapLibre GL JS 3D 지도 + JS 브리지(setRoute/updateProgress)
│  └─ sample_run.gpx                 # 포항 형산강 수변 5 km 샘플 (고도·심박·케이던스)
├─ lib/
│  ├─ main.dart                      # 앱 진입점, 재생 컨트롤, GPX · 헬스 커넥트 불러오기
│  ├─ app_colors.dart                # 레퍼런스 색상 팔레트
│  ├─ models/run_data.dart           # RunPoint/RunData, 거리·페이스·방위·1 km 마커 계산
│  ├─ models/health_session.dart     # 헬스 커넥트 세션·경로·심박·속도 모델
│  ├─ services/gpx_parser.dart       # GPX XML 파서
│  ├─ services/health_connect_service.dart  # 헬스 커넥트 MethodChannel 서비스
│  ├─ services/health_run_mapper.dart       # 헬스 커넥트 기록 → RunData 변환
│  └─ widgets/
│     ├─ hud_card.dart               # 2×3 HUD 카드
│     ├─ elevation_pace_chart.dart   # 고도·페이스 듀얼 그래프 (CustomPainter)
│     ├─ health_session_sheet.dart   # 최근 30일 운동 세션 바텀시트
│     └─ map_3d_view.dart            # WebView 지도 래퍼 (Flutter ↔ JS)
├─ test/gpx_parser_test.dart         # 파서·표시 포맷 단위 테스트
├─ test/health_run_mapper_test.dart  # 헬스 커넥트 기록 → RunData 변환 단위 테스트
└─ pubspec.yaml
```

## 로컬에서 실행·빌드하기

```bash
flutter pub get
flutter analyze          # 정적 검사
flutter test             # 단위 테스트
flutter run              # 안드로이드 기기/에뮬레이터
flutter build apk --release
# 결과: build/app/outputs/flutter-apk/app-release.apk
```

## 문제 해결

- **지도가 검게 나오고 오류 문구가 뜸** — 인터넷 연결(또는 사내 방화벽의 `unpkg.com`, `server.arcgisonline.com` 차단 여부)을 확인하세요.
- **"GPX 형식이 올바르지 않습니다"** — 파일이 GPX 1.0/1.1 XML인지 확인하세요. 트랙 포인트(`<trkpt>`)가 2개 이상이어야 합니다.
- **심박·케이던스가 0** — 해당 GPX에 확장 태그(`hr`/`cad`)가 없는 파일입니다. 거리·페이스·고도는 정상 표시됩니다. 헬스 커넥트 기록은 심박(HeartRateRecord)이 없으면 0으로 표시됩니다.
- **헬스 커넥트 목록이 비어 있음** — 헬스 커넥트 앱 > 내 건강 앱 > Run3D에서 읽기 권한이 켜져 있는지, 삼성 헬스 등 원본 앱이 헬스 커넥트에 기록을 쓰도록 설정되어 있는지 확인하세요.
- **"GPS 경로가 없는 운동이에요"** — 실내 러닝(트레드밀) 등 위치 기록이 없는 운동입니다. GPS가 기록된 다른 운동이나 GPX 파일을 선택하세요.
- **APK 설치가 막힘** — 위 "출처를 알 수 없는 앱 설치" 허용 후 다시 시도하세요.
