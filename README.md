# SparkRun — 3D 위성 지도 러닝 기록 뷰어 (구 Run3D)

GPX 러닝 기록과 **Android 헬스 커넥트** 운동 기록(삼성 헬스 · Nike Run Club 등)을 **3D 위성 지도** 위에서 네온 청록 경로로 재생해 주는 **무료 안드로이드 앱**입니다.
**실시간 러닝**을 누르면 폰 GPS로 위치를 실시간 측정해 달리는 동안 3D 지도에 경로를 바로 그리고, 완주 후 GPX로 저장·공유할 수 있습니다.
회원가입·광고·결제 없이, GPX 파일이나 헬스 커넥트 기록, 또는 폰 GPS 하나만 있으면 됩니다. 모든 기록은 기기 안에서만 처리되며 어디로도 업로드되지 않습니다.

## 화면 구성

0. **시작 화면 (v1.6.0 슬림 홈 · 앱 첫 진입)** — 나이키 런 스타일. 좌측 상단 **`≡` 햄버거 메뉴**, 제목, **현재 위치 지도**(미리보기: 수신 전 주황/회색 → 수신 후 녹색 마커), **러닝 모드**(① `목표 설정`(거리 km · 시간 분 스테퍼) ② `자유 러닝`), 큰 **`START` / `바로 시작`** 버튼만 남겼습니다. 음성 안내 상태 배지 · `GPX 불러오기` · `헬스 커넥트` · `샘플 보기` 는 모두 **`≡` 메뉴** 안에 있습니다.
   - **`≡` 메뉴 (v1.6.0 → v1.9.0)** — 🏃 러닝 시작(홈) · 📊 활동 · 🏆 챌린지 · 🤝 **함께 달리기(목표 공유)** · ⌚ **갤럭시 워치 연동** · 📥 GPX 불러오기 · ❤️ 헬스 커넥트 · 🗺️ 샘플 보기. v1.9.0에서 `음성 안내 상태` 타일은 숨겼습니다(음성 코치는 그대로 동작).
   - **🤝 함께 달리기 (v1.9.0)** — 로그인 없이 익명 프로필(닉네임)과 6자리 방 코드(`RUN-XXXX`)로 방을 만들거나 참여해, 이번 주 · 이번 달 목표(km) 대비 달성률 프로그레스 바 · 누적 km · 횟수 · 최근 완주를 친구와 실시간으로 봅니다. 친구에게 **👏 응원하기** 카운터, 초대 코드 복사 · 초대 문구 공유, 목표 수정, 방 나가기. 내 활동 기록에서 주간(월요일 시작) · 월간 누적을 자동 계산해 화면 진입 · 10초 새로고침 · 완주·저장 직후에 동기화합니다.
   - **⌚ 갤럭시 워치 연동 (v1.9.0)** — 연결된 워치 확인, 폰↔워치 실시간 동기화 상태(마지막 전송 · 워치 명령 · 워치 심박수), 헬스 커넥트 자동 동기화 안내. 러닝 중에는 폰의 시간 · 거리 · 페이스 · 심박수를 워치로 보내고, 워치의 시작 · 일시정지 · 재개 · 종료 명령을 폰이 받아 실행합니다.
   - **📊 활동 (v1.6.0)** — **주 / 월 / 년 / 전체** 기간 전환, 기간 선택(`2026년 12월`), 큰 총 거리(km), 러닝 횟수 · 평균 페이스 · 총 시간, 일별/월별 막대 그래프, 최근 활동 목록. 활동을 탭하면 상세 기록(날짜·시간, 제목 수정, 큰 거리, 페이스 · 시간 · 칼로리 추정 · 고도 상승, 1km 구간 기록, **`3D 지도로 재생`**)을 보여 줍니다. 완주·저장한 러닝은 `activity/run_history.json` 에 자동 누적 저장되고, GPX · 헬스 커넥트 기록도 재생 화면의 북마크 버튼으로 `내 활동에 저장` 할 수 있습니다.
   - **🏆 챌린지 (v1.6.0)** — 주간 5K/10K/15K · 월간 25K/30K/100K · 첫 러닝/3일·7일 연속 러닝 퀘스트의 진행률 · 남은 거리 · 남은 일수를 보여 주고, 달성하면 **`스탬프 획득!`** 축하 연출과 함께 스탬프 도장이 **내 스탬프함**에 쌓입니다(`activity/challenges.json`).
   - **여성 아나운서 보이스 (v1.6.0)** — 한국어 여성 보이스(`female`, `woman`, `ko-kr-x-ism`, `ko-kr-x-koc`, `kr-f`, `yuna`, `seoyeon` 등 키워드 + 로컬 · 고품질 점수)를 우선 선택하고, 기본 보이스여도 피치 1.08 · 말하기 속도 0.98 을 적용합니다.
1. **상단 헤더** — `| 2026.12.05 새벽 러닝 · Amazfit T-Rex 3` (GPX의 이름·기기 정보)
2. **HUD 카드 (2행 × 3열)** — 누적 거리(`km`), 현재 페이스(`/km`, 청록 강조), 경과 시간 / 현재 고도(`m`), 케이던스(`spm`), 심박(`bpm`, 붉은색 강조)
3. **3D 위성 지도** — `webview_flutter` + MapLibre GL JS + Esri World Imagery 타일. 55° 틸트, 진행 방향에 맞춘 부드러운 회전·카메라 추적, 빛나는 네온 시안 경로선, 1 km·2 km·3 km… 원형 마커, 현재 위치 삼각형 화살표
4. **듀얼 그래프** — 고도(파란 선 + 반투명 채움)와 페이스(청록 선), 현재 재생 지점 수직선 + 흰 점, 우측 상단 `현재시간 / 전체시간`
5. **재생 컨트롤 바** — 재생/일시정지, 배속 `1x / 2x / 4x / 8x`, `GPX 불러오기`, `헬스 커넥트`, `실시간 러닝`(시작 화면으로), `샘플`
6. **3 → 2 → 1 카운트다운** — `START` 뒤 전체 화면 오버레이(큰 숫자 애니메이션 + 음성 "3, 2, 1, 달리기를 시작합니다"). 뒤에서는 3D 지도가 미리 로딩됩니다.
7. **실시간 러닝 화면** — 상단 `● LIVE · 실시간 러닝`, 6칸 HUD, **목표 대비 현황 카드**(진행 막대 · 남은 거리/시간 · 평균 페이스 비교 · 1km 구간 기록 칩 · 최근 안내 · 음성 토글), 3D 지도, 실시간 고도·페이스 그래프, `[일시정지/계속하기]` `[완주·저장]` 컨트롤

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
4. **설치 → 열기**. 첫 화면은 **시작 화면**이며, 좌측 상단 **`≡` 메뉴 → `샘플 보기`**를 누르면 포항 형산강 수변 5 km 샘플 러닝이 재생 화면에 로드됩니다.

> 서명은 디버그 키를 사용하는 개인용 빌드입니다. Play 스토어 배포용이 아닙니다.

## 사용법

- 앱을 열면 **시작 화면**이 뜹니다. 상단 지도에서 현재 위치 마커(수신 전 주황/회색 → 수신 후 녹색)를 확인하고, **`목표 설정`** 또는 **`자유 러닝`** 모드를 골라 **`START`**(자유 러닝은 `바로 시작`)를 누르면 `3 → 2 → 1 → 달리기를 시작합니다` 카운트다운 뒤 3D 지도 실시간 러닝 화면으로 전환됩니다.
- **`≡` 메뉴 → `샘플 보기`**를 누르면 **샘플 러닝**(`assets/sample_run.gpx`, 포항 형산강 수변 5.06 km · 고도 · 심박 · 케이던스 포함)이 재생 화면에 준비됩니다.
- **`≡` 메뉴 → `GPX 불러오기`**로 Amazfit, Garmin, Strava, Samsung Health 등에서 내보낸 `.gpx` 파일을 열 수 있습니다.
- **`≡` 메뉴 → `헬스 커넥트`**를 누르면 헬스 커넥트에 저장된 최근 30일 운동 세션(운동 종류 · 날짜 · 시간 · 거리 · 출처 앱)을 목록으로 불러와, GPX 파일 없이도 선택한 운동의 GPS 경로 · 심박 · 속도 · 거리를 바로 3D로 재생합니다.
- **▶ 재생**을 누르면 지도 카메라가 진행 방향을 따라가며 경로가 네온 청록으로 그려지고, HUD와 그래프가 실시간으로 갱신됩니다.
- **배속 1x / 2x / 4x / 8x**로 재생 속도를 바꿀 수 있습니다.
- 지도를 손으로 드래그/확대하면 4초간 자동 추적이 잠시 멈춘 뒤 다시 따라갑니다.

### 실시간 GPS 러닝 (v1.2.0 · v1.4.0 시작 화면 개편 · v1.5.0 자동 일시정지/자율 모드)

- **시작 화면**에서 **러닝 모드**를 먼저 고릅니다: **`목표 설정`**(목표 거리 기본 5.0 km ±0.5 km · 목표 시간 기본 30분 ±1분) 또는 **`자유 러닝`**(목표 없이 바로 시작). 시작 화면 상단 지도의 현재 위치 마커는 위치가 꺼져 있으면 회색, GPS 수신 중이면 주황, 수신이 끝나면 녹색으로 바뀝니다. 위치 권한이 없을 때만 지도 아래 안내 칩을 탭해 권한 요청 · 위치 설정 · 앱 설정으로 이동합니다.
- **`START`(자유 러닝은 `바로 시작`)**를 누르면 위치·알림 권한을 확인한 뒤 **3 → 2 → 1 → 달리기를 시작합니다** 카운트다운(화면 중앙 큰 숫자 + 음성)을 세고, 3D 지도 실시간 러닝 화면으로 전환되면서 기록을 시작합니다. 카운트다운 동안 3D 지도를 미리 로딩해 전환이 즉시 이뤄집니다.
- 지도 카메라가 현재 위치와 진행 방향을 따라 **55° 3D 틸트**로 부드럽게 회전하며, 네온 경로선 · 1km 마커 · 현재 위치 화살표가 실시간으로 그려집니다.
- 화면을 꺼도 측정이 유지되도록 **포그라운드 위치 서비스**(`geolocator`, `WAKE_LOCK`)가 상태 알림("SparkRun 실시간 러닝")을 띄웁니다.
- GPS 정확도가 **25m보다 나쁜 측정값**과 직전 지점에서 **초속 12m를 넘는 비정상 점프**는 `lib/services/live_run_tracker.dart`에서 걸러냅니다. 페이스는 최근 15초 이동 거리로 계산합니다.
- **자동 일시정지 · 자동 재개 (v1.5.0)** — 달리는 중 이동 속도가 **0.8 m/s 미만**인 상태가 **3초** 이어지면 자동으로 일시정지하고, 정지 지점에서 **4m 이상** 떨어져 **0.8 m/s 이상**으로 다시 움직이면 자동으로 이어서 달립니다. 자동 일시정지 중에는 경과 시간 · 페이스가 멈추고 화면에 노란 `자동 일시정지` 배너가 뜹니다. **`일시정지` 버튼을 직접 누른 경우(수동 일시정지)는 다시 움직여도 자동으로 재개하지 않으며** `계속하기`를 눌러야 이어집니다.
- **`완주·저장`**을 누르면 방금 기록을 **GPX 1.1** 문자열로 만들어 앱 문서 폴더의 `runs/run_yyyyMMdd_HHmm.gpx`에 자동 저장하고, 즉시 그 기록으로 **3D 리플레이**로 전환합니다. 저장 완료 창이나 헤더의 공유 아이콘에서 **GPX 공유**(다른 앱으로 내보내기)를 할 수 있습니다.
- 헤더의 **✕**로 실시간 러닝을 저장하지 않고 시작 화면으로 돌아갈 수도 있습니다.
- 러닝 화면의 **목표 대비 현황 카드**(목표 설정 모드)는 진행 막대 · 남은 거리/시간 · 평균 페이스 비교(목표보다 빠름/유지/느림) · **1km 구간 기록 칩** · 최근 안내 문구를 보여 줍니다. **자유 러닝 모드**에서는 목표 카드 대신 **자유 러닝 HUD 카드**(거리 · 경과 시간 · 평균 페이스 · 1km 구간 기록 칩 · 최근 안내)가 표시됩니다.
- 음성 안내는 **항상 켜져 있습니다**(v1.5.0: 시작/러닝 화면의 음성 ON/OFF 토글과 `테스트` 버튼 삭제).

### 목표 코치 · 날씨 음성 안내 (v1.3.0 · v1.4.0 TTS 수정 · v1.5.0 자유 러닝 멘트)

- **1 km 지점을 지날 때마다** 음성으로 안내합니다: 이번 1 km 구간 페이스 + `남은 시간 ÷ 남은 거리`로 계산한 **앞으로 필요한 페이스**(예: "목표 시간 안에 완주하려면 남은 거리 4킬로미터를 킬로미터당 6분 페이스로 이어가세요"). 이미 목표 거리를 완주했거나 목표 시간을 초과한 경우에도 오류 없이 완주/격려 멘트로 바꿔 안내합니다. **자유 러닝**에서는 목표 대신 "1킬로미터 통과, 이번 구간 페이스는 6분 10초입니다" 형태로 안내합니다.
- **카운트다운이 끝나면** 현재 GPS 좌표로 무료 공개 API(Open-Meteo 예보 + 대기질, API 키 없음)를 조회해 현재 지역 기온 · 날씨 · 바람과 러닝 주의사항(폭염 · 한파 · 비 · 눈 · 천둥 · 안개 · 강풍 · 자외선 · 미세먼지 · 야간)을 음성으로 안내한 뒤 시작 멘트를 읽습니다. 네트워크가 느리거나 오프라인이면 짧은 타임아웃(3.5초) 뒤 기본 시작 멘트로 폴백해 달리기 시작을 막지 않습니다.
- **음성 출력(v1.4.0)** 은 Kotlin 네이티브 `TtsSpeaker`(`TextToSpeech` + `MethodChannel com.run3d.run3d/tts`)를 씁니다. 음악 · 이어폰과 같은 **미디어 채널**(`USAGE_MEDIA` + `CONTENT_TYPE_SPEECH`, `STREAM_MUSIC`)로 출력하고, `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK`로 음악을 잠시 줄인 채 안내한 뒤 발화가 끝나면 포커스를 반환합니다. 엔진 초기화는 **기기 기본 → 직전 성공 엔진 → Google TTS · 삼성 TTS → 설치된 다른 엔진** 순서로 재시도(6초 타임아웃)하고, `ko-KR → ko → 기기 기본 로케일`로 언어를 폴백합니다.
- 시작 화면의 **TTS 상태 배지**에 연결된 엔진 이름 · 초기화 성공 여부 · 오류 원인 · 미디어 볼륨 0 여부가 표시됩니다. 음성 안내는 항상 켜져 있으며(v1.5.0: ON/OFF 토글 · `테스트` 버튼 삭제) 발화가 실패하면 앱이 조용히 넘어가지 않고 오류 원인을 함께 안내합니다.
- 화면이 꺼져 있어도 geolocator 포그라운드 위치 서비스의 `PARTIAL_WAKE_LOCK`과 함께 1km 음성 안내가 이어집니다.

### 헬스 커넥트 연동 (v1.1.0 · v1.5.0 권한 반복 요청 수정)

- Android의 **헬스 커넥트 > 내 건강 앱** 목록에 `SparkRun`이 표시됩니다. 여기서 권한을 켜거나 끌 수 있습니다.
- 읽는 항목: `ExerciseSessionRecord`(운동 세션), `ExerciseRoute`(GPS 경로: 위도 · 경도 · 고도), `HeartRateRecord`(심박), `SpeedRecord`(속도), `DistanceRecord`(거리).
- **이미 허용한 권한은 다시 묻지 않습니다(v1.5.0)** — `헬스 커넥트` 버튼을 누르면 먼저 `checkPermissions` 로 허용 상태를 확인하고, 핵심 권한(`READ_EXERCISE`)이 이미 허용되어 있으면 앱 안의 권한 안내와 시스템 권한 화면을 띄우지 않고 바로 운동 목록을 불러옵니다. 처음 한 번만 핵심 권한 + 선택 권한(심박 · 속도 · 거리)을 함께 요청합니다.
- 다른 앱이 기록한 운동의 GPS 경로는 헬스 커넥트가 요구하는 대로 **운동을 선택할 때 한 번 동의**(경로 공유 대화상자)를 받은 뒤 불러옵니다.
- 실내 러닝(트레드밀)처럼 GPS 경로가 없는 운동을 선택하면 3D로 재생할 수 없다는 한국어 안내를 보여 줍니다.
- 헬스 커넥트 미설치/업데이트 필요 시 Play 스토어 안내를 띄웁니다. 권한을 처음 요청할 때만 앱 안에서 개인정보/권한 안내 다이얼로그를 먼저 보여 줍니다.

### 지원하는 GPX 정보

- `<trkpt lat lon>` / `<ele>` / `<time>`
- 확장 태그: `<gpxtpx:hr>`(심박), `<gpxtpx:cad>`(케이던스, spm) — Garmin TrackPointExtension 형식
- 제목·기기: `<metadata><name>`, `<trk><name>`, 루트 `creator` (없으면 파일 이름 사용)
- 타임스탬프가 없는 파일은 6:00/km 속도로 가정해 재생합니다.

## 요구 사항과 개인정보

- **인터넷 연결 필요**: 위성 지도 타일(Esri World Imagery)과 MapLibre GL JS(CDN)를 불러옵니다. 오프라인이면 지도 대신 안내 문구가 표시되고, GPX 파싱·그래프는 그대로 동작합니다.
- **권한**: 인터넷 · 네트워크 상태 확인, 헬스 커넥트는 사용자가 `헬스 커넥트` 버튼으로 불러올 때만 읽기 권한(운동 세션 · GPS 경로 · 심박 · 속도 · 거리)을 요청합니다. 위치 권한(`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`)과 알림 권한(`POST_NOTIFICATIONS`)은 시작 화면의 GPS 카드를 탭하거나 `START`를 누를 때만 요청하며, 화면이 꺼져도 측정을 유지하는 포그라운드 위치 서비스(`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `WAKE_LOCK`)를 사용합니다. 기기의 TTS 엔진 검색을 위해 `android.intent.action.TTS_SERVICE` 와 `com.google.android.tts` · `com.samsung.SMT` 패키지를 `<queries>` 로 선언합니다.
- **개인정보**: GPX 파일·헬스 커넥트 기록·실시간 GPS 기록은 기기 밖으로 전송·저장되지 않으며, 저장한 GPX는 앱 문서 폴더의 `runs/`에만 남습니다. 다만 실시간 러닝을 시작하면(카운트다운 후) 날씨 안내를 위해 현재 위도·경도만 Open-Meteo(`api.open-meteo.com`, `air-quality-api.open-meteo.com`)에 전송합니다. 헬스 커넥트 권한 화면의 '개인정보 처리방침' 링크로 앱의 권한 안내 화면이 열립니다.
- **함께 달리기(목표 공유, v1.9.0)**: 방을 만들거나 참여하면 **닉네임 · 주간/월간 목표 · 누적 거리 · 횟수 · 최근 완주 시각 · 응원 수**가 Firebase Realtime Database(`seungyong-studio-default-rtdb.firebaseio.com/sparkrun_rooms/{방코드}`)에 저장되어 같은 방 사람이 읽을 수 있습니다. 로그인 · 실명 없이 익명 `memberId` 로만 구분하며, 위치 · 경로는 올라가지 않습니다. 방에서 나가면 내 항목이 삭제됩니다.
- **갤럭시 워치 연동(v1.9.0)**: 폰과 워치 사이의 러닝 상태 · 명령 · 심박수는 Google Wear OS Data Layer(Bluetooth/Wi-Fi 로 연결된 두 기기 사이)로만 오가며 외부 서버에 저장하지 않습니다.

## 기술 스택

| 항목 | 사용 |
| --- | --- |
| 프레임워크 | Flutter (Dart 3, Material 3, `material_ui`) |
| 지도 | `webview_flutter` + MapLibre GL JS 4.7.1 + Esri World Imagery |
| GPX 파싱 | `xml` (GPX 1.0/1.1, TrackPointExtension) |
| 파일 선택 | `file_picker` |
| 실시간 GPS | `geolocator` (포그라운드 위치 서비스) · `permission_handler` · `share_plus` · `path_provider` |
| 음성 안내 | Kotlin 네이티브 `TextToSpeech` + `MethodChannel com.run3d.run3d/tts` (화면 꺼짐 · 이어폰 대응) |
| 날씨 | Open-Meteo 무료 공개 API (예보 + 대기질, 키 없음) · `dart:io HttpClient` |
| 그래프 | Flutter `CustomPainter` (고도 채움 + 페이스 라인) |
| 날짜 | `intl` |
| Android | `minSdk 26` (Android 8.0), `compileSdk = flutter.compileSdkVersion` (36), Java 17 |
| 헬스 커넥트 | `androidx.health.connect:connect-client:1.1.0` + Kotlin `MethodChannel` (Java/Kotlin 네이티브) |
| 목표 공유 (v1.9.0) | Firebase Realtime Database REST(`sparkrun_rooms/{roomCode}`) · `dart:io HttpClient` · 익명 memberId(로컬 UUID) · `share_plus` |
| 갤럭시 워치 (v1.9.0) | `com.google.android.gms:play-services-wearable:20.0.1` (DataClient · MessageClient · WearableListenerService) · 워치 앱 `wear/` = Kotlin + Jetpack Compose for Wear OS 1.6.1 |
| CI/CD | GitHub Actions — `build-apk.yml` (Flutter 3.50.4, Java 17) |

## 프로젝트 구조

```
run3d/
├─ .github/workflows/build-apk.yml   # push 시 APK 빌드·아티팩트 업로드·Release 첨부
├─ android/                          # 표준 Flutter Android 프로젝트 (INTERNET · 헬스 커넥트 · 위치/포그라운드 서비스 권한, minSdk 26)
│  └─ app/src/main/kotlin/com/run3d/run3d/
│     ├─ MainActivity.kt             # MethodChannel · 권한 요청 · 경로 동의 ActivityResult
│     ├─ TtsSpeaker.kt               # 화면 꺼짐 대응 네이티브 TTS (미디어 채널 · 포커스 덕킹 · 엔진 폴백 · 상태 진단)
│     ├─ HealthConnectRepository.kt  # 헬스 커넥트 세션 · 경로 · 심박 · 속도 · 거리 읽기
│     ├─ WearSyncBridge.kt           # (v1.9.0) MethodChannel com.run3d.run3d/wear — 워치 노드 조회 · 러닝 상태 전송 · 핑
│     └─ SparkRunWearListenerService.kt # (v1.9.0) 워치의 /sparkrun/cmd · /sparkrun/hr 수신 → Flutter
├─ wear/                             # (v1.9.0) 갤럭시 워치(Wear OS) 컴패니언 앱 — 독립 Gradle 프로젝트 (Kotlin + Compose for Wear OS)
│  ├─ settings.gradle.kts · build.gradle.kts · gradle.properties
│  └─ app/src/main/java/com/run3d/run3d/wear/
│     ├─ MainActivity.kt             # Data Layer 리스너 등록 · BODY_SENSORS 권한
│     ├─ WearApp.kt                  # 원형 AMOLED 다크 UI (대기 · 러닝 중 · 완료)
│     ├─ RunController.kt            # 워치 러닝 상태 · 자체 경과 타이머 · 폰 상태 반영
│     ├─ WearMessenger.kt            # MessageClient/DataClient (/sparkrun/state · cmd · hr)
│     └─ HeartRateMonitor.kt         # TYPE_HEART_RATE 센서
├─ assets/
│  ├─ map.html                       # MapLibre GL JS 3D 지도 + JS 브리지(setRoute/updateProgress/startLiveTrack/appendLivePoint)
│  └─ sample_run.gpx                 # 포항 형산강 수변 5 km 샘플 (고도·심박·케이던스)
├─ lib/
│  ├─ main.dart                      # 앱 진입점, 시작 화면 · 카운트다운 · 실시간 러닝 · GPX/헬스 커넥트 재생
│  ├─ app_colors.dart                # 레퍼런스 색상 팔레트
│  ├─ models/run_data.dart           # RunPoint/RunData, 거리·페이스·방위·1 km 마커 계산
│  ├─ models/health_session.dart     # 헬스 커넥트 세션·경로·심박·속도 모델
│  ├─ services/gpx_parser.dart       # GPX XML 파서
│  ├─ services/health_connect_service.dart  # 헬스 커넥트 MethodChannel 서비스
│  ├─ services/health_run_mapper.dart       # 헬스 커넥트 기록 → RunData 변환
│  ├─ services/live_location_service.dart   # geolocator 위치 스트림 · 포그라운드 알림 · GPS 상태 probe · 권한
│  ├─ services/live_run_tracker.dart        # GPS 필터링 · 페이스 · km 마커 · GPX 1.1 생성
│  ├─ services/run_coach.dart               # 목표 거리·시간 · 1km 구간/필요 페이스 음성 멘트 계산
│  ├─ services/run_flow.dart                # 화면 흐름 상태 머신 (시작 → 카운트다운 → 달리기 → 재생)
│  ├─ services/run_progress.dart            # 목표 대비 현황 · 1km 구간 기록 계산
│  ├─ services/start_countdown.dart         # 3 → 2 → 1 → 달리기를 시작합니다 카운트다운 단계
│  ├─ services/gps_status.dart              # GPS 수신 상태 문구 · 정확도 등급
│  ├─ services/weather_service.dart         # Open-Meteo 날씨 조회 · 러닝 주의사항 멘트
│  ├─ services/tts_service.dart             # 네이티브 TTS MethodChannel 래퍼 (상태 배지 · 결과 파싱)
│  ├─ services/goal_share_service.dart      # (v1.9.0) 함께 달리기 — 방 코드 · 통계 계산 · Firebase RTDB REST · 컨트롤러
│  ├─ services/wear_watch_service.dart      # (v1.9.0) 갤럭시 워치 MethodChannel 래퍼 (명령 스트림 · 심박 스트림)
│  ├─ screens/goal_share_screen.dart        # (v1.9.0) 함께 달리기 (목표 공유) 화면
│  └─ widgets/
│     ├─ wear_watch_sheet.dart       # (v1.9.0) 갤럭시 워치 연동 시트
│     ├─ live_start_screen.dart      # 나이키 런 스타일 시작 화면 (목표 스테퍼 · GPS · TTS 배지 · START)
│     ├─ countdown_overlay.dart      # 3 → 2 → 1 전체 화면 카운트다운 오버레이
│     ├─ goal_progress_card.dart     # 목표 대비 현황 · 1km 구간 칩 · 음성 토글 카드
│     ├─ hud_card.dart               # 2×3 HUD 카드
│     ├─ elevation_pace_chart.dart   # 고도·페이스 듀얼 그래프 (CustomPainter)
│     ├─ health_session_sheet.dart   # 최근 30일 운동 세션 바텀시트
│     └─ map_3d_view.dart            # WebView 지도 래퍼 (Flutter ↔ JS, 라이브 브리지)
├─ test/gpx_parser_test.dart         # 파서·표시 포맷 단위 테스트
├─ test/health_run_mapper_test.dart  # 헬스 커넥트 기록 → RunData 변환 단위 테스트
├─ test/live_run_tracker_test.dart   # GPS 필터링 · 페이스 · GPX 생성 단위 테스트
├─ test/run_coach_test.dart          # 구간 페이스 · 남은 거리 필요 페이스 · 분기 멘트 테스트
├─ test/weather_advisory_test.dart   # 날씨 파싱 · 러닝 주의사항 멘트 · 오프라인 폴백 테스트
├─ test/start_countdown_test.dart    # 3 → 2 → 1 → 시작 단계 순서 테스트
├─ test/gps_status_test.dart         # GPS 상태 문구 · 정확도 등급 테스트
├─ test/run_flow_test.dart           # 화면 흐름 상태 머신 전환 테스트
├─ test/run_progress_test.dart       # 목표 대비 현황 · 1km 구간 기록 계산 테스트
├─ test/tts_service_test.dart        # TTS 상태 배지 · 발화 결과 파싱 · 채널 연동 테스트
├─ test/live_start_screen_test.dart  # 시작 화면(지도·모드) · 카운트다운 · 목표/자유 러닝 카드 위젯 테스트
├─ test/health_permission_policy_test.dart # 헬스 커넥트 권한 판별(반복 요청 방지) 단위 테스트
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

### 갤럭시 워치 앱 빌드 (v1.9.0)

`wear/` 는 폰 앱과 분리된 독립 Gradle 프로젝트입니다 (폰 앱 빌드에 영향 없음).

```bash
cd wear
./gradlew :app:assembleRelease     # 결과: wear/app/build/outputs/apk/release/app-release.apk
./gradlew :app:assembleDebug       # 결과: wear/app/build/outputs/apk/debug/app-debug.apk
```

- `ANDROID_HOME` · Java 17 이 필요합니다. 로컬 사본: `downloads/sparkrun-wear-v1.9.0-release.apk` (약 20.6MB, debug 서명).
- 설치: 워치에서 **개발자 옵션 · ADB 디버깅(Wi-Fi)** 을 켜고 `adb install -r app-release.apk` (또는 Wear OS 에서 APK 설치).
- GitHub Actions 에 워치 빌드 job 을 추가하려면 `build-apk.yml` 에 아래 job 을 붙이면 됩니다(`workflows` 권한은 저장소 소유자가 GitHub 웹에서 커밋):

```yaml
  build-wear:
    name: Build Wear APK
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - name: Build wear APK
        working-directory: wear
        run: |
          chmod +x gradlew
          ./gradlew :app:assembleRelease
      - name: Upload wear APK
        uses: actions/upload-artifact@v4
        with:
          name: sparkrun-wear-apk
          path: wear/app/build/outputs/apk/release/app-release.apk
          if-no-files-found: error
```

## 문제 해결

- **지도가 검게 나오고 오류 문구가 뜸** — 인터넷 연결(또는 사내 방화벽의 `unpkg.com`, `server.arcgisonline.com` 차단 여부)을 확인하세요.
- **"GPX 형식이 올바르지 않습니다"** — 파일이 GPX 1.0/1.1 XML인지 확인하세요. 트랙 포인트(`<trkpt>`)가 2개 이상이어야 합니다.
- **심박·케이던스가 0** — 해당 GPX에 확장 태그(`hr`/`cad`)가 없는 파일입니다. 거리·페이스·고도는 정상 표시됩니다. 헬스 커넥트 기록은 심박(HeartRateRecord)이 없으면 0으로 표시됩니다.
- **헬스 커넥트 목록이 비어 있음** — 헬스 커넥트 앱 > 내 건강 앱 > SparkRun에서 읽기 권한이 켜져 있는지, 삼성 헬스 등 원본 앱이 헬스 커넥트에 기록을 쓰도록 설정되어 있는지 확인하세요.
- **"GPS 경로가 없는 운동이에요"** — 실내 러닝(트레드밀) 등 위치 기록이 없는 운동입니다. GPS가 기록된 다른 운동이나 GPX 파일을 선택하세요.
- **음성이 전혀 안 나옴 / 특정 구간만 무음** — 시작 화면의 **TTS 상태 배지**로 연결된 엔진 이름과 오류 원인을 먼저 확인하세요. `TTS 초기화 실패` 로 표시되면 설정 > 언어 및 입력 > 텍스트 음성 변환에서 음성 엔진과 한국어 음성을 설치·선택하세요. `미디어 볼륨 0` 이면 미디어 볼륨을 올리세요. 삼성 기기의 `사운드 어시스턴트 > 앱별 소리` 로 SparkRun 소리가 다른 기기로 빠져 있지 않은지도 확인하세요.
- **실시간 러닝에서 거리가 늘지 않음** — GPS 신호가 잡힐 때까지(야외 하늘 아래) 잠시 기다리세요. 정확도 25m 초과 측정값과 초속 12m 초과 점프는 자동으로 버려집니다. 기기 절전 설정에서 SparkRun을 "제한 없음"으로 두면 화면이 꺼진 상태의 기록이 더 안정적입니다.
- **저장한 GPX 위치** — 앱 문서 폴더의 `runs/run_yyyyMMdd_HHmm.gpx`. 저장 완료 창의 `GPX 공유`로 다른 앱에 내보낼 수 있습니다.
- **APK 설치가 막힘** — 위 "출처를 알 수 없는 앱 설치" 허용 후 다시 시도하세요.
