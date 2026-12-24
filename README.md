# Run3D — 3D 위성 지도 러닝 기록 뷰어

GPX 러닝 기록을 **3D 위성 지도** 위에서 네온 청록 경로로 재생해 주는 **무료 안드로이드 앱**입니다.
회원가입·광고·결제 없이, GPX 파일 하나만 있으면 됩니다. 모든 기록은 기기 안에서만 처리되며 어디로도 업로드되지 않습니다.

## 화면 구성

1. **상단 헤더** — `| 2026.12.05 새벽 러닝 · Amazfit T-Rex 3` (GPX의 이름·기기 정보)
2. **HUD 카드 (2행 × 3열)** — 누적 거리(`km`), 현재 페이스(`/km`, 청록 강조), 경과 시간 / 현재 고도(`m`), 케이던스(`spm`), 심박(`bpm`, 붉은색 강조)
3. **3D 위성 지도** — `webview_flutter` + MapLibre GL JS + Esri World Imagery 타일. 55° 틸트, 진행 방향에 맞춘 부드러운 회전·카메라 추적, 빛나는 네온 시안 경로선, 1 km·2 km·3 km… 원형 마커, 현재 위치 삼각형 화살표
4. **듀얼 그래프** — 고도(파란 선 + 반투명 채움)와 페이스(청록 선), 현재 재생 지점 수직선 + 흰 점, 우측 상단 `현재시간 / 전체시간`
5. **컨트롤 바** — 재생/일시정지, 배속 `1x / 2x / 4x / 8x`, `GPX 불러오기`, `샘플 러닝 테스트`

> 배속 기준: `1x` = 실제 1초에 러닝 60초 재생 (약 30분 러닝이 1x에서 30초).

## APK 다운로드

빌드는 GitHub Actions가 자동으로 수행합니다 (`main` 브랜치 push 시).

| 방법 | 경로 |
| --- | --- |
| **GitHub Release (권장)** | https://github.com/mobile5318-ship-it/run3d-app/releases/latest/download/run3d-release.apk |
| Actions 아티팩트 | 저장소 **Actions → Build APK → 최신 실행 → Artifacts → `run3d-release-apk`** (`run3d-release.apk`가 든 zip) |

## 설치 방법 (Android 7.0 이상)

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
- 지도를 손으로 드래그/확대하면 4초간 자동 추적이 잠시 멈춘 뒤 다시 따라갑니다.

### 지원하는 GPX 정보

- `<trkpt lat lon>` / `<ele>` / `<time>`
- 확장 태그: `<gpxtpx:hr>`(심박), `<gpxtpx:cad>`(케이던스, spm) — Garmin TrackPointExtension 형식
- 제목·기기: `<metadata><name>`, `<trk><name>`, 루트 `creator` (없으면 파일 이름 사용)
- 타임스탬프가 없는 파일은 6:00/km 속도로 가정해 재생합니다.

## 요구 사항과 개인정보

- **인터넷 연결 필요**: 위성 지도 타일(Esri World Imagery)과 MapLibre GL JS(CDN)를 불러옵니다. 오프라인이면 지도 대신 안내 문구가 표시되고, GPX 파싱·그래프는 그대로 동작합니다.
- **권한**: 인터넷 및 네트워크 상태 확인만 사용합니다. 위치 권한은 요청하지 않습니다.
- **개인정보**: GPX 파일과 러닝 기록은 기기 밖으로 전송되지 않습니다.

## 기술 스택

| 항목 | 사용 |
| --- | --- |
| 프레임워크 | Flutter (Dart 3, Material 3, `material_ui`) |
| 지도 | `webview_flutter` + MapLibre GL JS 4.7.1 + Esri World Imagery |
| GPX 파싱 | `xml` (GPX 1.0/1.1, TrackPointExtension) |
| 파일 선택 | `file_picker` |
| 그래프 | Flutter `CustomPainter` (고도 채움 + 페이스 라인) |
| 날짜 | `intl` |
| Android | `minSdk 24` (Android 7.0), `compileSdk = flutter.compileSdkVersion` (36), Java 17 |
| CI/CD | GitHub Actions — `build-apk.yml` (Flutter 3.50.4, Java 17) |

## 프로젝트 구조

```
run3d/
├─ .github/workflows/build-apk.yml   # push 시 APK 빌드·아티팩트 업로드·Release 첨부
├─ android/                          # 표준 Flutter Android 프로젝트 (INTERNET 권한, minSdk 24)
├─ assets/
│  ├─ map.html                       # MapLibre GL JS 3D 지도 + JS 브리지(setRoute/updateProgress)
│  └─ sample_run.gpx                 # 포항 형산강 수변 5 km 샘플 (고도·심박·케이던스)
├─ lib/
│  ├─ main.dart                      # 앱 진입점, 재생 컨트롤, GPX 불러오기
│  ├─ app_colors.dart                # 레퍼런스 색상 팔레트
│  ├─ models/run_data.dart           # RunPoint/RunData, 거리·페이스·방위·1 km 마커 계산
│  ├─ services/gpx_parser.dart       # GPX XML 파서
│  └─ widgets/
│     ├─ hud_card.dart               # 2×3 HUD 카드
│     ├─ elevation_pace_chart.dart   # 고도·페이스 듀얼 그래프 (CustomPainter)
│     └─ map_3d_view.dart            # WebView 지도 래퍼 (Flutter ↔ JS)
├─ test/gpx_parser_test.dart         # 파서·표시 포맷 단위 테스트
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
- **심박·케이던스가 0** — 해당 GPX에 확장 태그(`hr`/`cad`)가 없는 파일입니다. 거리·페이스·고도는 정상 표시됩니다.
- **APK 설치가 막힘** — 위 "출처를 알 수 없는 앱 설치" 허용 후 다시 시도하세요.
