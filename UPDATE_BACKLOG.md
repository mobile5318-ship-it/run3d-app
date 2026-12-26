# SparkRun 업데이트 백로그 (실기기 피드백)

## v1.9.0+10 (2026-12-26) — 함께 달리기(목표 공유) · 갤럭시 워치(Wear OS) 연동 · 메뉴 정리

### 1. `≡` 메뉴 `음성 안내 상태` 타일 숨김
- `AppMenuDrawer`(`lib/widgets/app_menu_drawer.dart`)에서 `음성 안내 상태` 타일을 숨겼다. TTS 음성 코치(1km 구간 안내 · 일시정지/재개 · 시작/완주 멘트)는 그대로 동작한다.
- 메뉴 구성: 러닝 시작 · 활동 · 챌린지 · **함께 달리기(목표 공유)** · **갤럭시 워치 연동** · GPX 불러오기 · 헬스 커넥트 · 샘플 보기 (버전 표기 `v1.9.0`).

### 2. 로그인 없는 실시간 목표 공유 — `함께 달리기`
- **백엔드**: Firebase Realtime Database `seungyong-studio-default-rtdb.firebaseio.com` 의 공개 경로 `/sparkrun_rooms/{roomCode}` (보안 규칙에 `sparkrun_rooms/$room` 읽기·쓰기만 추가, 스튜디오 방 경로·루트 잠금은 그대로). REST API 사용: 방 생성 `PUT /sparkrun_rooms/{code}.json`, 내 현황 `PATCH /sparkrun_rooms/{code}/members/{memberId}.json`, 방 조회 `GET`, 응원 `PUT .../cheerCount.json` (ETag `If-Match` 조건부), 나가기 `DELETE`.
- `lib/services/goal_share_service.dart` · `lib/screens/goal_share_screen.dart`:
  - 로그인 없이 기기에서 만든 익명 `memberId`(32자 hex) + 닉네임(기본 `러너-XXXX`, 본명 없음)을 `goal_share/profile.json` 에 저장.
  - **새 방 만들기**(`RUN-XXXX`, 헷갈리는 I·O·0·1 제외 32^4 조합) / **방 코드로 참여**(대소문자 · `RUN-` 접두사 생략 허용).
  - 주간 · 월간 목표(km) 설정. 내 `RunRecord` 활동 기록에서 이번 주(월요일 시작) · 이번 달 누적 거리 · 달성률(%) · 횟수 · 최근 완주 시각을 계산해 방에 자동 동기화(화면 진입 · 10초 자동 새로고침 · 새로고침 버튼 · **완주·저장 직후**).
  - 같은 방 친구의 주간/월간 달성률 프로그레스 바 · 누적 km · 횟수 · 최근 완주 · **👏 응원하기** 카운터(+1, 내 현황 PATCH 가 응원 수를 덮어쓰지 않음) · 초대 코드 복사 / 초대 문구 공유(시스템 공유 시트).
  - 목표 수정 · 방 나가기(서버에서 내 항목 삭제, 기기의 `memberId` 는 유지).

### 3. 삼성 갤럭시 워치(Wear OS) 컴패니언 앱 + 폰 연동
- **폰 앱**:
  - `android/app/build.gradle.kts` 에 `com.google.android.gms:play-services-wearable:20.0.1` 추가.
  - `WearSyncBridge.kt`(`MethodChannel com.run3d.run3d/wear`: `getConnectedWatch` · `sendRunState` · `requestPing`) — 러닝 상태(상태 · 거리 · 경과 시간 · 최근 15초 페이스 · 심박수)를 `DataClient` + `MessageClient` `/sparkrun/state` 로 전송.
  - `SparkRunWearListenerService.kt`(`WearableListenerService`, `AndroidManifest.xml` 에 `BIND_LISTENER` · `MESSAGE_RECEIVED` · `DATA_CHANGED` / `pathPrefix="/sparkrun"` 등록) — 워치의 `/sparkrun/cmd`(start · pause · resume · stop) 와 `/sparkrun/hr`(심박수)를 받아 Flutter 로 전달.
  - `lib/services/wear_watch_service.dart` + `lib/widgets/wear_watch_sheet.dart`(`≡` > `갤럭시 워치 연동`): 연결된 워치 확인, 마지막 폰→워치 전송 · 워치 명령 · 워치 심박수 표시, 헬스 커넥트 자동 동기화 안내.
  - 라이브 러닝 연동: 시작/카운트다운 · 0.5초 티커마다 상태 브로드캐스트, 일시정지 · 재개 · 완주 · 나가기에서 동기화, 워치 명령으로 시작 · 일시정지 · 재개 · 완주 실행, 워치 심박수를 러닝 HUD 심박 칸에 표시.
- **워치 앱 (`wear/`, 독립 Gradle 프로젝트 → 폰 빌드와 분리)**:
  - Kotlin + Jetpack Compose for Wear OS(`androidx.wear.compose:compose-material:1.6.1` · `play-services-wearable:20.0.1`), `applicationId = com.run3d.run3d` · `minSdk 30`.
  - 원형 AMOLED 다크 UI(`#0B0F17` · `#FF6B2C` 오렌지): 대기 화면(폰 연결 상태 + 원형 `START` 버튼) / 러닝 중 화면(시간 · 거리 · 페이스 · 심박수 + 일시정지·재개 · 종료 버튼) / 완료 요약 화면.
  - `WearMessenger.kt`: MessageClient `/sparkrun/cmd` · `/sparkrun/hr` 전송, `/sparkrun/state` 수신(Message + DataItem). `HeartRateMonitor.kt`: `TYPE_HEART_RATE` 센서(BODY_SENSORS). `RunController.kt`: 자체 경과 타이머 + 폰 상태 반영.
  - 로컬 빌드 성공: `wear/app/build/outputs/apk/release/app-release.apk` (약 20.6MB, debug 서명). 사본 `downloads/sparkrun-wear-v1.9.0-release.apk`.
- **워치 빌드 방법**: `cd wear && ./gradlew :app:assembleRelease` (또는 `assembleDebug`). GitHub Actions 에 추가하려면 워크플로우에 job 을 하나 붙이면 된다(아래 안내 참조).

---
## v1.8.0+9 (2026-12-26) — SparkRun 리브랜딩 · Speed Flame 아이콘

- 앱 이름을 **Run3D → SparkRun** 으로 변경 (`AndroidManifest.xml` `android:label`, 앱 타이틀 · 메뉴 · 시작 화면 헤더 · 공유 카드 워터마크 · 공유 문구 · 알림 제목 · GPX creator 기본값).
- 앱 아이콘을 **Speed Flame**(`downloads/sparkrun_icon_1.png`)으로 교체: 레거시 `mipmap-*/ic_launcher.png` 5종 + 적응형 아이콘(`mipmap-anydpi-v26/ic_launcher.xml`, 배경 `#0B0F17`, 포그라운드 `ic_launcher_foreground.png` 5종, 안전 영역 66dp 안에 불꽃이 들어오도록 여백 조정).
- `≡` 메뉴 상단 아이콘을 SparkRun 로고(`assets/sparkrun_logo.png`)로 교체, 메뉴 버전 표기 기본값 `v1.8.0`.
- `applicationId` · Kotlin 패키지(`com.run3d.run3d`) · 저장소 경로는 호환성을 위해 유지.

## v1.7.0+8 (2026-12-25) — 공유 카드 · 앨범 권한 · 나가기 버튼 · 3초 롱프레스 · 음성 안내

사용자 실기기 피드백과 v1.6.0 백로그를 통합한 업데이트입니다.

### 1. 챌린지 참여 확인 팝업 + 미참여 상태 자동 스탬프
- `ChallengeScreen`: `참여하기`를 탭하면 **"이 챌린지에 참여하시겠습니까?"** (`아니오` / `예`) 확인 다이얼로그를 띄우고 `예`를 눌렀을 때만 참여 상태로 바뀐다. (`참여 중`을 다시 누르면 참여 해제)
- `ChallengeService.awardForRecords` · `completedUniqueIds`: **`참여하기`를 누르지 않은 챌린지라도** 기록이 목표 조건(5km · 10km · 25km · 첫 러닝 · 연속 러닝 등)을 달성하면 자동으로 참여 처리(`ChallengeRepository.joinAll`) + 스탬프를 즉시 지급한다. 완주·저장 직후(`_syncStamps`)와 챌린지 화면을 열 때 모두 적용된다.

### 2. 자유 러닝 모드 버튼 문구 통일
- `LiveStartScreen`: 자유 러닝 모드의 `바로 시작` → **`START`** (목표 설정 모드와 동일).

### 3. 러닝 중 헤더 정리 & `✕ 나가기` 알약 버튼
- `LiveRunHeader`(분리된 위젯): 최상단 헤더의 `자동 일시정지 · 움직이면 자동 재개` 등 상태 멘트를 삭제.
- 오른쪽에 크고 누르기 쉬운 알약형 **`✕ 나가기`** 버튼을 배치. 탭하면 **"기록을 저장하지 않고 종료할까요?"** 확인 후 저장 없이 즉시 시작 화면(홈)으로 돌아간다. (기록이 쌓이지 않은 실내 테스트 중에도 확인 후 종료)

### 4. v1.6.0 백로그 반영
- **일시정지 / 재개 TTS**: 자동 일시정지 · 수동 일시정지 → `운동을 일시정지합니다`, 자동·수동 재개 → `운동을 다시 시작합니다` (`RunCoach.pauseSpeech` / `resumeSpeech`).
- **완주·저장 3초 롱프레스**: `FinishHoldButton` — 버튼을 **3초 이상 길게 눌러야** 원형 진행 링이 차오르며 완전 종료(저장)된다. 손을 떼면 취소된다. (`✕ 나가기`와 별개)

### 5. 완주 기록 SNS 공유 카드 (나이키 런 클럽 스타일)
- `ActivityDetailScreen`과 완주 저장 완료 다이얼로그에 **`공유하기`** 버튼 추가.
- `ShareCardScreen` · `ShareCardPreview`: 앨범(갤러리)에서 고른 사진(`image_picker`) 또는 기본 다크 그라데이션 배경 위에 큰 거리(km) · 평균 페이스 · 시간 · 날짜 · 제목 · 칼로리 · SparkRun 워터마크를 얹은 카드를 미리 보여 준다.
- `ShareCardExporter`: `RepaintBoundary` 로 3배(1080×1350) 고화질 PNG 렌더링 → 앱 문서 폴더 `share_cards/`에 저장 → `share_plus` Android 시스템 공유 시트(인스타그램 · 카카오톡 등)로 전달.
- `AndroidManifest.xml`: `READ_MEDIA_IMAGES` + `READ_EXTERNAL_STORAGE`(maxSdkVersion 32) 권한 명시. `pubspec.yaml`: `image_picker` 추가.

---

## ~~다음 업데이트(v1.7.0 예정) 백로그 — 2026-12-25 사용자 요청~~ — v1.7.0+8 반영 완료
- ~~**운동 일시정지 / 재개 시 음성 안내**~~ → v1.7.0 반영.
- ~~**운동 종료 시 정지(종료) 버튼 3초 롱프레스**~~ → v1.7.0 반영.

---
## v1.6.0+7 (2026-12-25) — 슬림 홈·≡ 메뉴 · 누적 활동 · 챌린지 스탬프 · 여성 아나운서 보이스

나이키 런 클럽(NRC) 스크린샷 3장 레퍼런스로 요청받은 4가지 기능입니다.

### 1. 초기 화면 슬림화 + 좌측 상단 `≡` 햄버거 메뉴(Drawer)
- 홈(`LiveStartScreen`)에는 **제목 · `≡` 메뉴 버튼 · 3D 지도(GPS 마커) · `목표 설정`/`자유 러닝` 선택 · `START`/`바로 시작`**만 남김. 목표 스테퍼(거리·시간)는 `목표 설정` 을 고른 경우에만 표시.
- 기존 홈의 음성 안내 상태 배지와 GPX 불러오기 · 헬스 커넥트 · 샘플 보기 버튼은 `AppMenuDrawer`(≡ 메뉴)로 이동.
- 메뉴 항목: 🏃 러닝 시작(홈) · 📊 활동 · 🏆 챌린지 · 📥 GPX 불러오기 · ❤️ 헬스 커넥트 · 🗺️ 샘플 보기 · 🔊 음성 안내 상태(엔진 · 보이스 · 볼륨 진단 시트).

### 2. 누적 활동량 정산 화면 (`📊 활동`)
- `ActivityScreen`: **주 / 월 / 년 / 전체** 기간 탭, 기간 선택(`2026년 12월`, ‹ › 이동), 굵고 큰 총 거리(km), **러닝 횟수 · 평균 페이스 · 총 시간**, 일별/월별 막대 그래프(평균 점선 포함), **최근 활동** 목록.
- 최근 활동 카드를 탭하면 `ActivityDetailScreen`: 날짜·시간, **제목 수정**, 큰 거리 숫자, 페이스 · 시간 · **칼로리 추정**(65kg 기준) · 고도 상승 · 케이던스 · 평균 심박, **1km 구간 기록**, **`3D 지도로 재생`** 버튼(재생 화면으로 전환).
- `RunHistoryRepository`: 실시간 러닝 완주·저장 시 `activity/run_history.json` 에 자동 누적 저장(앱 재시작 후에도 유지). GPX · 헬스 커넥트 · 샘플을 재생 화면에서 열었을 때 헤더의 북마크 버튼으로 **`내 활동에 저장`** 가능.
- 기본 제목은 `화요일 아침 러닝` · `금요일 오후 러닝` 처럼 요일 + 시간대 + 러닝.
- `ActivityStatsCalculator`: 주(월~일) · 월 · 년 · 전체 집계와 막대 버킷 계산(2년 초과 전체는 연별 막대).

### 3. 챌린지 & 스탬프 보상 (`🏆 챌린지`)
- `ChallengeScreen`: 주간 **5K / 10K / 15K**, 월간 **25K / 30K / 100K**, 퀘스트 **첫 러닝 · 3일 연속 · 7일 연속** 챌린지 목록, 참여(참여하기/참여 중) 토글, 진행률 막대 · 남은 거리 · 남은 일수(오늘 제외) 표시.
- 목표 달성 시 **`스탬프 획득!`** 축하 다이얼로그(육각 스탬프 도장 애니메이션)를 띄우고 **내 스탬프함**에 도장이 쌓임. `activity/challenges.json` 에 스탬프 · 참여 상태 영구 저장.
- `ChallengeService`: 진행률 · 달성(10m 오차) · 연속 러닝 일수 · 스탬프 지급(기간별 1회) 로직.

### 4. 음성 안내를 여성 아나운서 목소리로
- `TtsSpeaker.kt`: 한국어 초기화 후 `tts.voices` 를 조회해 여성 보이스 키워드(`female`, `woman`, `여성`, `ko-kr-x-ism`, `ko-kr-x-koc`, `kr-f`, `yuna`, `seoyeon` 등)와 로컬 · 고품질 여부로 점수를 매겨 한국어 여성 보이스를 우선 선택(`setVoice`).
- 보이스가 없거나 성별 구분이 안 되는 기본 보이스여도 `setPitch(1.08f)` · `setSpeechRate(0.98f)` 를 기본 적용.
- `TtsSpeaker.status()` 에 `voice`(선택된 보이스 이름)를 추가해 `≡` 메뉴의 음성 안내 상태에서 확인 가능. Dart `TtsStatus.voice` / `voiceLabel` 추가.
- **실기기 확인 필요**: 삼성 기기에서 선택된 보이스 이름 · 여성 아나운서 톤 · 1km 음성 안내.

## v1.5.0+6 (2026-12-25) — 자동 일시정지 · 시작 화면 지도 · 모드 선택 · 헬스 커넥트 권한 수정

### 1. 러닝 자동 일시정지 · 자동 재개
- `LiveRunTracker` 에 `LivePauseMode`(none · manual · auto) 추가.
- 달리는 중 이동 속도(직전 승인 지점 기준 또는 기기 속도)가 **0.8 m/s 미만**인 상태가 **3초** 이어지면 자동 일시정지(`auto`). 경과 시간 · 페이스는 `마지막 움직임 + 3초`에서 멈춘다.
- 자동 일시정지 중에는 GPS 스트림을 끄지 않고 계속 받아, 정지 지점에서 **4m 이상** 떨어지고 **0.8 m/s 이상**으로 움직이면 자동 재개한다. (1~3m GPS 지터로는 재개하지 않음)
- 사용자가 직접 누른 일시정지(`manual`)는 GPS를 끊고 다시 움직여도 자동 재개하지 않는다. `계속하기` 로만 이어진다.
- 자동 일시정지 중 화면: 헤더 `자동 일시정지 · 움직이면 자동 재개`, 노란 `자동 일시정지` 배너 표시.
- 오정지 방지를 위해 연속 2개 측정값이 움직임일 때만 '움직임 시각'을 갱신하고, 라이브 GPS `distanceFilter` 를 4m → 2m 로 줄였다.
- **실기기 확인 필요**: 달리다가 신호 대기로 멈추면 3초 뒤 자동 일시정지되고 다시 달리면 이어지는지, 가만히 서 있을 때 재개/일시정지가 반복되지 않는지.

### 2. 시작 화면: GPS 문구 대신 지도 + 현재 위치 마커
- 시작 화면 상단에 3D 위성 지도(미리보기 모드)를 띄우고, 지도 위 현재 위치 마커가 **위치 꺼짐=회색 / GPS 수신 중=주황 / 수신 완료=녹색**으로 바뀐다.
- `assets/map.html` 에 `startPreview()` · `updatePreviewLocation(lat, lng, state)` 추가, `Map3DView(preview: true, previewLocation: ...)` 로 제어.
- `"GPS 연결됨"` · `"GPS 수신 중"` 텍스트 카드를 없앴다. 위치 권한이 없을 때만 지도 아래에 탭하여 여는 안내 칩을 띄운다.

### 3. 음성 안내 항상 켜짐
- 시작 화면 · 러닝 화면의 음성 ON/OFF 토글과 `테스트` 버튼 삭제. TTS 엔진 폴백 · 상태 배지 · 오류 안내는 유지.

### 4. 러닝 모드 두 가지 선택
- 시작 화면에 `목표 설정` · `자유 러닝` 모드 버튼 추가. 자유 러닝은 목표 입력 없이 카운트다운 후 3D 지도로 진입(`바로 시작` 버튼).
- 자유 러닝은 1km 통과 시 `"X킬로미터 통과, 이번 구간 페이스는 Y분 Z초입니다"` 로 안내하고, 러닝 화면에는 목표 카드 대신 **자유 러닝 HUD 카드**(거리 · 경과 시간 · 평균 페이스 · 1km 구간 기록 칩 · 최근 안내)를 보여 준다.

### 5. 헬스 커넥트가 매번 권한을 묻던 원인과 수정
- **원인**: `_openHealthConnect()` 가 허용 상태를 확인하지 않고 **매번** 앱 안의 `헬스 커넥트 권한 안내` 다이얼로그(`권한 요청` 버튼)를 먼저 띄웠다. Dart 쪽에 권한 조회 API가 없어 이미 허용했어도 매번 `권한 요청` 안내가 나왔다.
- **추가 위험**: 네이티브 `requiredPermissions` 가 4개 읽기 권한 전부를 필수로 비교해, 기기/헬스 커넥트 버전에서 일부(속도 등)가 허용되지 않으면 `containsAll == false` 로 계속 권한 화면을 다시 띄울 수 있었다. 대화상자 결과 Set 만 믿고 실제 허용 상태를 다시 확인하지도 않았다.
- **수정**:
  - 네이티브 `checkPermissions` 추가(현재 허용 목록 반환), Dart `HealthConnectService.checkPermissions()` · `HealthPermissionPolicy` 추가. 핵심 권한(`READ_EXERCISE`)이 이미 허용되어 있으면 안내 다이얼로그와 시스템 권한 화면을 **다시 띄우지 않는다**.
  - 필수 = `READ_EXERCISE`, 선택 = `READ_HEART_RATE` · `READ_SPEED` · `READ_DISTANCE`(처음 한 번만 함께 요청), `READ_EXERCISE_ROUTES` · `READ_HEALTH_DATA_IN_BACKGROUND` 는 동의 전용이라 필수 집합에서 제외.
  - 권한 화면이 닫히면 `getGrantedPermissions()` 로 실제 허용 상태를 다시 확인한다.
- **참고**: 다른 앱(삼성 헬스 등)이 기록한 운동의 GPS 경로는 헬스 커넥트 정책상 운동을 선택할 때마다 한 번씩 `경로 공유 동의` 대화상자가 뜬다(시스템 동작).

---

기록일: 2026-12-25 (v1.3.0+4 실기기 테스트 피드백)
상태: **v1.4.0+5 에서 모두 해결 (2026-12-25)**

## 1. 음성 안내 미출력 문제 — ✅ v1.4.0 해결
- **증상**: 음악 재생 중 1km 음성 없음 / 음악 없이 단독 실행 2km 도 무음 / 시작 시 날씨·시작 멘트조차 무음.
- **원인 후보 (삼성 안드로이드)**:
  1. `USAGE_ASSISTANCE_NAVIGATION_GUIDANCE` 출력 경로가 삼성 기기·이어폰에서 별도 볼륨 채널(또는 무음)로 빠질 수 있음.
  2. TTS 엔진 초기화 4초 타임아웃 시 상태가 `FAILED` 로 고정되고 늦게 온 초기화 콜백을 버려, 이후 모든 발화가 재시도 루프로 실패.
  3. 기본 엔진(삼성 TTS) 한국어 음성 미설치·초기화 실패 시 다른 엔진(Google TTS 등)으로 폴백 없음.
  4. `speak()` 가 결과를 보지 않고 항상 `true` 를 돌려줘 Dart 쪽에서 실패를 감지하지 못하고 경고도 없었음.
- **적용한 수정**:
  - `TtsSpeaker.kt`: `USAGE_MEDIA` + `CONTENT_TYPE_SPEECH` + `KEY_PARAM_STREAM=STREAM_MUSIC`, `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK` 로 미디어 채널 덕킹 발화 후 포커스 반환.
  - 엔진 초기화 6초 타임아웃 · 실패 시 다음 엔진으로 넘어가는 폴백 체인(직전 성공 → 기기 기본 → `com.google.android.tts` · `com.samsung.SMT` → 설치된 엔진), `ko-KR → ko → 기기 기본 로케일` 폴백, 초기화 전/실패 상태에서 `speak` 시 재초기화.
  - `speak` 가 `ok/error/cancelled` 결과를 비동기로 반환, `status()` 가 엔진 이름 · 초기화 상태 · 한국어 여부 · 마지막 오류 · 미디어 볼륨을 제공.
  - `MainActivity.kt` 채널 갱신, `AndroidManifest.xml` 에 TTS 엔진 패키지 `<queries>` 추가.
  - `tts_service.dart` / 시작 화면 TTS 상태 배지 + `테스트` 스낵바로 엔진명 · 초기화 성공 여부 · 오류 원인 표시.
  - 화면 꺼짐: geolocator `AndroidSettings(foregroundNotificationConfig: ... enableWakeLock: true)` + `WAKE_LOCK` 재점검(유지), 시작 화면 GPS probe 스트림은 포그라운드 알림 없이 동작.
- **실기기 확인 필요**: 설치 후 시작 화면 TTS 배지(엔진명) · `테스트` 소리 · 카운트다운 음성 · 1km/2km 안내(화면 꺼짐 포함).

## 2. 초기 화면 흐름 & 나이키 런(NRC) 스타일 시작 카운트다운 — ✅ v1.4.0 해결
- **구현**:
  - 앱 첫 진입이 **시작 화면**(`LiveStartScreen`)으로 바뀜: 큰 목표 거리(±0.5km) · 목표 시간(±1분) 스테퍼 + 목표 코칭 ON/OFF, **GPS 수신 상태**(`GPS 수신 중...` → `GPS 연결됨 (정확도 Xm)`, 권한/위치 서비스 안내 탭), 음성 안내 토글 · TTS 상태 배지 · `테스트`, 큰 **`START`** 버튼, 하단 `GPX 불러오기` · `헬스 커넥트` · `샘플 보기`.
  - `START` → **3 → 2 → 1 → 달리기를 시작합니다** 전체 화면 카운트다운(큰 숫자 애니메이션 + 음성) → **3D 지도 실시간 러닝 화면**으로 전환. 카운트다운 동안 뒤에서 지도를 미리 로딩.
  - 러닝 화면: `● LIVE` 헤더 + ✕(종료), HUD, **목표 대비 현황 카드**(진행 막대 · 남은 거리/시간 · 평균 페이스 비교 · 1km 구간 기록 칩 · 최근 안내 · 음성 토글), 3D 지도, 그래프, `[일시정지/계속하기]` `[완주·저장]`.
  - 화면 흐름은 `lib/services/run_flow.dart` 상태 머신으로 분리해 테스트.
- **남은 참고 사항**: 시작 화면에서 위치 권한은 자동 요청하지 않고 GPS 카드 탭 또는 `START` 시 요청. START 는 권한만 허용되면 GPS fix 전에도 누를 수 있음(수신 중 표시).
