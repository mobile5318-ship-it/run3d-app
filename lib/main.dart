import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'app_colors.dart';
import 'models/health_session.dart';
import 'models/run_challenge.dart';
import 'models/run_data.dart';
import 'models/run_record.dart';
import 'screens/activity_screen.dart';
import 'screens/challenge_screen.dart';
import 'screens/goal_share_screen.dart';
import 'screens/share_card_screen.dart';
import 'services/challenge_repository.dart';
import 'services/challenge_service.dart';
import 'services/goal_share_service.dart';
import 'services/gps_status.dart';
import 'services/gpx_parser.dart';
import 'services/health_connect_service.dart';
import 'services/health_run_mapper.dart';
import 'services/live_location_service.dart';
import 'services/live_run_tracker.dart';
import 'services/run_coach.dart';
import 'services/run_flow.dart';
import 'services/run_history_repository.dart';
import 'services/run_progress.dart';
import 'services/start_countdown.dart';
import 'services/tts_service.dart';
import 'services/wear_watch_service.dart';
import 'services/weather_service.dart';
import 'widgets/app_menu_drawer.dart';
import 'widgets/countdown_overlay.dart';
import 'widgets/elevation_pace_chart.dart';
import 'widgets/finish_hold_button.dart';
import 'widgets/free_run_card.dart';
import 'widgets/goal_progress_card.dart';
import 'widgets/health_session_sheet.dart';
import 'widgets/hud_card.dart';
import 'widgets/live_run_header.dart';
import 'widgets/live_start_screen.dart';
import 'widgets/map_3d_view.dart';
import 'widgets/stamp_earned_dialog.dart';
import 'widgets/wear_watch_sheet.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const Run3DApp());
}

class Run3DApp extends StatelessWidget {
  const Run3DApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SparkRun',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.teal,
          secondary: AppColors.teal,
          surface: AppColors.card,
        ),
        splashFactory: InkRipple.splashFactory,
      ),
      home: const RunScreen(),
    );
  }
}

class RunScreen extends StatefulWidget {
  const RunScreen({super.key});

  @override
  State<RunScreen> createState() => _RunScreenState();
}

class _RunScreenState extends State<RunScreen> with WidgetsBindingObserver {
  /// 1x 재생 속도: 실제 1초에 러닝 60초를 재생한다.
  static const double _basePlaybackRate = 60.0;
  static const Duration _tickInterval = Duration(milliseconds: 50);
  static const List<int> _speeds = [1, 2, 4, 8];

  /// 시작 화면 → 카운트다운 → 달리기 → 재생 화면 흐름 상태 머신.
  final RunFlow _flow = RunFlow();

  // ── GPX · 헬스 커넥트 재생 상태 ──
  RunData? _data;
  int _index = 0;
  double _elapsed = 0; // 재생 위치(러닝 경과 초)
  int _speed = 1;
  bool _playing = false;
  bool _loading = false;
  Timer? _timer;
  final HealthConnectService _healthConnect = HealthConnectService();
  bool _rationaleDialogOpen = false;

  // ── 실시간 러닝 상태 ──
  final GlobalKey<Map3DViewState> _mapKey = GlobalKey<Map3DViewState>();
  final GlobalKey<Map3DViewState> _setupMapKey = GlobalKey<Map3DViewState>();
  final LiveLocationService _liveLocation = LiveLocationService();
  LiveRunTracker? _liveTracker;
  StreamSubscription<Position>? _gpsSubscription;
  StreamSubscription<Position>? _probeSubscription;
  Timer? _liveTimer;
  Timer? _countdownTimer;
  StartCountdown? _countdown;
  String? _lastSavedGpxPath;
  bool _finishingLive = false;

  // ── 시작 화면 상태 ──
  GpsStatus _gpsStatus = const GpsStatus(checking: true);
  TtsStatus _ttsStatus =
      const TtsStatus(ready: false, korean: false, state: 'NONE');

  /// 시작 화면 지도에 표시할 최근 GPS 측정 위치 (probe 스트림에서 받은 마지막 값).
  Position? _probePosition;

  // ── 목표 코칭 · 음성 안내 상태 ──
  // v1.5.0: 음성 안내는 항상 켜져 있다. (ON/OFF 토글 · 테스트 버튼 없음)
  final TtsService _tts = TtsService();
  final WeatherService _weather = WeatherService();
  RunGoal _goal = const RunGoal();
  bool _goalEnabled = true;
  int _announcedKmCount = 0;
  int _liveSessionId = 0;
  Completer<Position>? _firstFixCompleter;
  String? _lastAnnouncement;
  bool _ttsWarned = false;

  // ── v1.6.0: 햄버거 메뉴 · 누적 활동 · 챌린지 스탬프 ──
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final RunHistoryRepository _history = RunHistoryRepository();
  final ChallengeRepository _challengeRepo = ChallengeRepository();

  /// 지금 재생 중인 기록이 '내 활동'의 저장 기록이면 그 id. (아니면 null)
  String? _currentRecordId;

  // ── v1.9.0: 함께 달리기 (목표 공유) · 갤럭시 워치 연동 ──
  late final GoalShareController _goalShare = GoalShareController(
    backend: FirebaseGoalShareBackend(),
    store: GoalShareLocalStore(),
    recordsProvider: () async {
      if (!_history.isLoaded) await _history.load();
      return _history.records;
    },
  );
  final WearWatchService _wear = WearWatchService();
  StreamSubscription<WearCommand>? _wearCommandSub;
  StreamSubscription<int>? _wearHeartRateSub;
  int? _wearHeartRate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _healthConnect.setMethodCallHandler((call) async {
      if (call.method == 'showRationale') {
        unawaited(_handleRationaleIntent());
      }
      return null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_enterSetup());
    });
    unawaited(_checkPendingRationale());
    unawaited(_history.load());
    unawaited(_challengeRepo.load());
    // v1.9.0: 갤럭시 워치(Wear OS) 명령·심박수 수신 + 로컬 목표 공유 프로필 읽기.
    _wear.attach();
    _wearCommandSub = _wear.commands.listen(_onWearCommand);
    _wearHeartRateSub = _wear.heartRates.listen(_onWearHeartRate);
    unawaited(_goalShare.loadLocal());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _countdownTimer?.cancel();
    _liveTimer?.cancel();
    _gpsSubscription?.cancel();
    _probeSubscription?.cancel();
    unawaited(_tts.stop());
    _healthConnect.setMethodCallHandler(null);
    unawaited(_wearCommandSub?.cancel());
    unawaited(_wearHeartRateSub?.cancel());
    _wear.dispose();
    _goalShare.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _flow.isSetup) {
      // 설정 화면에서 위치 권한 · 서비스를 켜고 돌아온 경우 다시 확인한다.
      unawaited(_startLocationProbe());
      unawaited(_refreshTtsStatus());
    }
  }

  void _setData(RunData data) {
    _timer?.cancel();
    setState(() {
      _data = data;
      _index = 0;
      _elapsed = 0;
      _playing = false;
    });
  }

  // ───────────────────────── 시작 화면 ─────────────────────────

  /// 앱 첫 화면(시작 화면)으로 들어간다.
  Future<void> _enterSetup() async {
    _timer?.cancel();
    _timer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _liveTimer?.cancel();
    _liveTimer = null;
    await _gpsSubscription?.cancel();
    _gpsSubscription = null;
    await _probeSubscription?.cancel();
    _probeSubscription = null;
    _liveTracker = null;
    _countdown = null;
    _firstFixCompleter = null;
    _liveSessionId++;
    _probePosition = null;
    _playing = false;
    _finishingLive = false;
    _currentRecordId = null;
    if (_flow.isReplay) _flow.closeReplay();
    _flow.exitLive();
    if (mounted) {
      setState(() {
        _data = null;
        _index = 0;
        _elapsed = 0;
      });
    }
    unawaited(_refreshTtsStatus(ensure: true));
    unawaited(_startLocationProbe());
  }

  /// 위치 권한 · 위치 서비스 상태를 확인하고, 준비되면 GPS 정확도 표시용 스트림을 연다.
  Future<void> _startLocationProbe({bool requestPermission = false}) async {
    await _probeSubscription?.cancel();
    _probeSubscription = null;
    if (!mounted || !_flow.isSetup) return;
    setState(() => _gpsStatus = _gpsStatus.copyWith(checking: true));

    GpsStatus next;
    try {
      final serviceEnabled = await _liveLocation.isServiceEnabled();
      var permission = await _liveLocation.checkPermission();
      if (requestPermission && permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      final granted = permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
      final keepFix = granted && serviceEnabled && _gpsStatus.hasFix;
      next = GpsStatus(
        serviceEnabled: serviceEnabled,
        permissionGranted: granted,
        permissionDeniedForever: permission == LocationPermission.deniedForever,
        accuracyMeters: keepFix ? _gpsStatus.accuracyMeters : null,
        checking: false,
      );
    } catch (_) {
      next = const GpsStatus(checking: false);
    }
    if (!mounted) return;
    setState(() => _gpsStatus = next);
    if (!next.ready || !_flow.isSetup) return;

    _probeSubscription = _liveLocation.probeStream().listen(
      (position) {
        if (!mounted || !_flow.isSetup) return;
        final previous = _probePosition;
        final updated = _gpsStatus.withAccuracy(position.accuracy);
        _probePosition = position;
        final moved = previous == null ||
            previous.latitude != position.latitude ||
            previous.longitude != position.longitude;
        if (updated != _gpsStatus || moved) {
          setState(() => _gpsStatus = updated);
        }
      },
      onError: (_) {
        // 일시적인 GPS 오류는 다음 측정값을 기다린다.
      },
      cancelOnError: false,
    );
  }

  /// GPS 상태 카드를 탭했을 때: 권한 요청 · 위치 설정 · 앱 설정으로 안내한다.
  Future<void> _onGpsStatusTap() async {
    if (!_flow.isSetup || _loading) return;
    if (!_gpsStatus.serviceEnabled) {
      await _liveLocation.openLocationSettings();
      return;
    }
    if (!_gpsStatus.permissionGranted) {
      if (_gpsStatus.permissionDeniedForever) {
        await _liveLocation.openAppSettings();
      } else {
        await _startLocationProbe(requestPermission: true);
      }
      return;
    }
    await _startLocationProbe();
  }

  Future<void> _refreshTtsStatus({bool ensure = false}) async {
    final status = ensure ? await _tts.ensureReady() : await _tts.status();
    if (!mounted) return;
    setState(() => _ttsStatus = status);
  }

  /// START 버튼: 위치 권한을 확인한 뒤 카운트다운을 시작한다.
  Future<void> _onStartPressed() async {
    if (_flow.isCountdown || _loading || !_flow.isSetup) return;
    setState(() => _loading = true);
    final status = await _liveLocation.ensureReady();
    if (!mounted) return;
    setState(() => _loading = false);
    if (status != LiveLocationStatus.ready) {
      await _handleLocationStatus(status);
      if (mounted) unawaited(_startLocationProbe());
      return;
    }
    await _beginCountdown();
  }

  Future<void> _beginCountdown() async {
    if (!_flow.beginCountdown()) return;
    await _probeSubscription?.cancel();
    _probeSubscription = null;
    _timer?.cancel();
    _liveTracker = LiveRunTracker();
    _announcedKmCount = 0;
    _liveSessionId++;
    _firstFixCompleter = null;
    _lastAnnouncement = null;
    _finishingLive = false;
    unawaited(_tts.stop());
    _countdown = StartCountdown();
    setState(() => _data = null);

    // 카운트다운 동안 3D 지도를 라이브 모드로 미리 로딩해 둔다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _flow.isCountdown) {
        _mapKey.currentState?.startLiveTrack();
      }
    });

    final step = _countdown!.current;
    if (step != null) {
      unawaited(_speak(step.speech, flush: true));
    }
    _scheduleCountdownStep();
    _pushWearState();
  }

  void _scheduleCountdownStep() {
    _countdownTimer?.cancel();
    final step = _countdown?.current;
    if (step == null) return;
    _countdownTimer = Timer(step.duration, _advanceCountdown);
  }

  void _advanceCountdown() {
    final countdown = _countdown;
    if (countdown == null || !_flow.isCountdown) return;
    final finished = countdown.advance();
    if (finished) {
      unawaited(_finishCountdown());
      return;
    }
    final step = countdown.current;
    if (step != null) {
      unawaited(_speak(step.speech));
    }
    if (mounted) setState(() {});
    _scheduleCountdownStep();
  }

  /// 카운트다운 완료: 3D 지도 실시간 러닝 화면으로 전환하고 기록을 시작한다.
  Future<void> _finishCountdown() async {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    final tracker = _liveTracker;
    if (tracker == null || !_flow.beginRun()) {
      _countdown = null;
      return;
    }
    final now = DateTime.now();
    tracker.start(now);
    _announcedKmCount = 0;
    _lastAnnouncement = null;
    _liveSessionId++;
    _firstFixCompleter = Completer<Position>();
    _subscribeGps();
    _startLiveTicker();
    _pushWearState();
    if (!mounted) return;
    setState(() => _countdown = null);
    final startGoal = _goalEnabled ? _goal : null;
    unawaited(_announceStart(_liveSessionId, startGoal));
  }

  // ───────────────────────── GPX · 샘플 ─────────────────────────

  Future<void> _loadSample() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final content = await rootBundle.loadString('assets/sample_run.gpx');
      final data = GpxParser.parse(content, fileName: 'sample_run.gpx');
      if (!mounted) return;
      _enterReplayWith(data);
    } on GpxParseException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('샘플 러닝을 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 기록(샘플 · GPX · 헬스 커넥트)을 3D 재생 화면으로 연다.
  /// (`내 활동`에 이미 저장된 기록이 아니므로 활동에 저장 버튼이 보인다.)
  void _enterReplayWith(RunData data) {
    if (_flow.isSetup) {
      _flow.openReplay();
      final probe = _probeSubscription;
      _probeSubscription = null;
      unawaited(probe?.cancel());
    }
    _currentRecordId = null;
    _setData(data);
  }

  /// `📊 활동` → 상세 → `3D 지도로 재생` 으로 연 기록을 재생 화면에 띄운다.
  void _openRecordReplay(RunRecord record) {
    if (_flow.isSetup) {
      _flow.openReplay();
      final probe = _probeSubscription;
      _probeSubscription = null;
      unawaited(probe?.cancel());
    }
    if (!_flow.isReplay) return;
    _currentRecordId = record.id;
    _setData(record.toRunData());
  }

  // ───────────────────────── 메뉴 · 활동 · 챌린지 (v1.6.0) ─────────────────────────

  /// `≡` 메뉴의 📊 활동 화면을 연다. 상세에서 3D 재생을 고르면 그 기록을 재생한다.
  Future<void> _openActivityScreen() async {
    final result = await Navigator.of(context).push<RunRecord>(
      MaterialPageRoute(
        builder: (_) => ActivityScreen(history: _history),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      _openRecordReplay(result);
    } else {
      setState(() {});
    }
  }

  /// `≡` 메뉴의 🏆 챌린지 화면을 연다.
  Future<void> _openChallengeScreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ChallengeScreen(
          history: _history,
          challenges: _challengeRepo,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  /// `≡` 메뉴의 🤝 함께 달리기 (목표 공유) 화면을 연다 (v1.9.0).
  Future<void> _openGoalShareScreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GoalShareScreen(controller: _goalShare),
      ),
    );
    if (mounted) setState(() {});
  }

  /// `≡` 메뉴의 ⌚ 갤럭시 워치 연동 시트를 연다 (v1.9.0).
  Future<void> _openWearWatchSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => WearWatchSheet(wear: _wear),
    );
  }

  /// 워치 명령(start/pause/resume/stop)을 폰 러닝에 반영한다.
  void _onWearCommand(WearCommand command) {
    if (!mounted) return;
    switch (command) {
      case WearCommand.start:
        if (_flow.isSetup) {
          unawaited(_onStartPressed());
          return;
        }
        if (_flow.isPaused) unawaited(_resumeLive());
        break;
      case WearCommand.pause:
        if (_flow.isRunning) unawaited(_pauseLive());
        break;
      case WearCommand.resume:
        if (_flow.isPaused) unawaited(_resumeLive());
        break;
      case WearCommand.stop:
        if (_flow.isRunning || _flow.isPaused) unawaited(_finishLive());
        break;
    }
    _pushWearState();
  }

  /// 워치가 보낸 심박수를 러닝 HUD 에 표시한다.
  void _onWearHeartRate(int bpm) {
    if (!mounted) return;
    setState(() => _wearHeartRate = bpm);
  }

  /// 지금 러닝 상태를 워치로 보낸다 (v1.9.0).
  void _pushWearState() {
    final tracker = _liveTracker;
    final elapsed = tracker != null && tracker.isStarted
        ? tracker.elapsedAt(DateTime.now())
        : 0.0;
    final status = _flow.isRunning
        ? 'running'
        : _flow.isPaused
            ? 'paused'
            : _flow.isCountdown
                ? 'countdown'
                : 'idle';
    final state = WearRunState(
      status: status,
      distanceMeters: tracker?.totalDistance ?? 0.0,
      elapsedSeconds: elapsed,
      paceSecondsPerKm: tracker?.currentPace,
      heartRate: _wearHeartRate ?? tracker?.lastPoint?.hr,
    );
    unawaited(_wear.sendRunState(state));
  }

  /// 지금까지의 기록으로 새로 달성한 챌린지 스탬프를 스탬프함에 저장하고 돌려준다.
  /// v1.7.0: 참여하기를 누르지 않은 챌린지라도 달성하면 자동 참여 처리한다.
  Future<List<RunStamp>> _syncStamps() async {
    if (!_challengeRepo.isLoaded) await _challengeRepo.load();
    return ChallengeService.awardForRecords(
      records: _history.records,
      stamps: _challengeRepo.stamps,
      now: DateTime.now(),
      joinCompleted: _challengeRepo.joinAll,
      addStamps: _challengeRepo.addStamps,
    );
  }

  /// 재생 중인 GPX · 헬스 커넥트 기록을 '내 활동'에 저장한다.
  Future<void> _saveReplayToActivity() async {
    final data = _data;
    if (data == null) return;
    if (_currentRecordId != null) {
      _showInfoMessage('이미 내 활동에 저장된 기록이에요.');
      return;
    }
    try {
      final record = await _history.addRun(data);
      final fresh = await _syncStamps();
      if (!mounted) return;
      setState(() => _currentRecordId = record.id);
      _showInfoMessage('내 활동에 저장했어요. (${record.title})');
      if (fresh.isNotEmpty) {
        await showStampEarnedDialog(context, fresh);
      }
    } catch (_) {
      _showMessage('활동에 저장하지 못했어요.');
    }
  }

  /// 재생 화면을 닫고 시작 화면으로 돌아간다.
  void _exitReplay() {
    if (!_flow.closeReplay()) return;
    unawaited(_enterSetup());
  }

  Future<void> _pickGpxFile() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        _showMessage('선택한 파일을 읽을 수 없습니다.');
        return;
      }
      final content = utf8.decode(bytes, allowMalformed: true);
      final data = GpxParser.parse(content, fileName: file.name);
      if (!mounted) return;
      _enterReplayWith(data);
    } on GpxParseException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('GPX 파일을 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          backgroundColor: const Color(0xFF7F1D1D),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  void _showInfoMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(
              color: Color(0xFF04141A),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.teal,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  // ───────────────────────── 헬스 커넥트 ─────────────────────────

  Future<void> _checkPendingRationale() async {
    final pending = await _healthConnect.consumeRationaleRequest();
    if (pending && mounted) {
      await _handleRationaleIntent();
    }
  }

  Future<void> _handleRationaleIntent() async {
    if (_rationaleDialogOpen || !mounted) return;
    final pending = await _healthConnect.consumeRationaleRequest();
    if (!pending || !mounted) return;
    _rationaleDialogOpen = true;
    try {
      await _showRationaleDialog(allowRequest: false);
    } finally {
      _rationaleDialogOpen = false;
    }
  }

  Future<void> _openHealthConnect() async {
    if (_loading) return;
    final availability = await _healthConnect.checkAvailability();
    if (!mounted) return;

    if (availability == HealthConnectAvailability.unavailable) {
      await _showInstallDialog();
      return;
    }
    if (availability == HealthConnectAvailability.updateRequired) {
      await _showUpdateDialog();
      return;
    }

    // v1.5.0: 이미 허용한 권한은 다시 묻지 않는다.
    // (예전에는 허용 상태를 확인하지 않고 매번 앱 안의 '권한 요청' 안내를 띠우고
    //  시스템 권한 화면까지 다시 띠워, 사용자가 매번 권한을 요청받는다고 느꼈다.)
    final permission = await _healthConnect.checkPermissions();
    if (!mounted) return;

    if (permission.needsRequest) {
      // 권한 요청 전에 앱 안에서 어떤 데이터를 왜 읽는지 먼저 설명한다.
      final proceed = await _showRationaleDialog(allowRequest: true);
      if (proceed != true || !mounted) return;

      setState(() => _loading = true);
      final bool granted;
      try {
        granted = await _healthConnect.requestPermissions();
      } on HealthConnectException catch (e) {
        _showMessage(e.message);
        return;
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      if (!mounted) return;
      if (!granted) {
        await _showDialog(
          title: '헬스 커넥트 권한이 필요해요',
          message:
              '운동 기록을 불러오려면 헬스 커넥트에서 운동 세션 · GPS 경로 · 심박 · 속도 · 거리 읽기 권한을 허용해 주세요.\n'
              '권한은 헬스 커넥트 앱 > 내 건강 앱 > SparkRun에서 언제든 바꿀 수 있습니다.',
        );
        return;
      }
    }

    setState(() => _loading = true);
    try {
      final sessions = await _healthConnect.fetchSessions(days: 30);
      if (!mounted) return;
      if (sessions.isEmpty) {
        await _showDialog(
          title: '최근 30일 운동 기록이 없어요',
          message: '헬스 커넥트에 저장된 최근 30일 운동 세션이 없습니다.\n'
              '삼성 헬스 · Nike Run Club 등에서 운동을 기록하면 여기에 표시됩니다.',
        );
        return;
      }

      setState(() => _loading = false);
      final selected = await HealthSessionSheet.show(context, sessions);
      if (selected == null || !mounted) return;

      setState(() => _loading = true);
      await _loadHealthSession(selected);
    } on HealthConnectException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('헬스 커넥트 기록을 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadHealthSession(HealthSession session) async {
    var detail =
        await _healthConnect.fetchSessionDetail(session.id, session: session);
    if (!mounted) return;

    if (detail.status == HealthSessionDetailStatus.consentRequired) {
      final consent = await _showRouteConsentDialog();
      if (consent != true || !mounted) return;
      final granted = await _healthConnect.requestRouteConsent(session.id);
      if (!mounted) return;
      if (!granted) {
        await _showDialog(
          title: 'GPS 경로를 불러오지 못했어요',
          message: '헬스 커넥트에서 이 운동의 경로 공유를 허용하지 않아 GPS 경로를 불러올 수 없습니다.\n'
              '허용하면 이 운동을 3D 지도에서 재생할 수 있어요.',
        );
        return;
      }
      detail =
          await _healthConnect.fetchSessionDetail(session.id, session: session);
      if (!mounted) return;
    }

    if (detail.status == HealthSessionDetailStatus.ok) {
      try {
        final data = HealthRunMapper.map(
          session: detail.session,
          route: detail.route,
          heartRates: detail.heartRates,
          speeds: detail.speeds,
        );
        if (!mounted) return;
        _enterReplayWith(data);
        _showInfoMessage('헬스 커넥트에서 "${data.title}" 기록을 불러왔습니다.');
      } on HealthRunException catch (e) {
        await _showDialog(title: 'GPS 경로가 없는 운동이에요', message: e.message);
      }
      return;
    }

    if (detail.status == HealthSessionDetailStatus.consentRequired) {
      await _showDialog(
        title: 'GPS 경로 접근 동의가 필요해요',
        message: '다른 앱이 기록한 운동의 GPS 경로는 헬스 커넥트에서 한 번 동의해야 불러올 수 있어요.',
      );
      return;
    }

    await _showDialog(
      title: 'GPS 경로가 없는 운동이에요',
      message: HealthRunMapper.noRouteMessage,
    );
  }

  Future<bool?> _showRationaleDialog({required bool allowRequest}) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => _DarkDialog(
        icon: Icons.health_and_safety_rounded,
        title: '헬스 커넥트 권한 안내',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: const [
            _RationaleItem(
                icon: Icons.directions_run_rounded,
                text: '운동 기록: 운동 종류 · 시작/종료 시각'),
            _RationaleItem(
                icon: Icons.route_rounded, text: 'GPS 경로: 위도 · 경도 · 고도'),
            _RationaleItem(icon: Icons.favorite_rounded, text: '심박: 운동 중 심박수'),
            _RationaleItem(
                icon: Icons.speed_rounded, text: '속도 · 거리: 페이스 · 누적 거리'),
            SizedBox(height: 12),
            Text(
              'SparkRun은 선택한 운동을 기기 안에서만 3D 지도로 보여 주며, 어떤 기록도 외부로 전송하거나 저장하지 않습니다.\n'
              '권한은 헬스 커넥트 앱 > 내 건강 앱 > SparkRun에서 언제든 바꿀 수 있습니다.',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12.5, height: 1.45),
            ),
          ],
        ),
        actions: allowRequest
            ? [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('닫기',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
                FilledButton(
                  style: _tealButtonStyle,
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('권한 요청'),
                ),
              ]
            : [
                FilledButton(
                  style: _tealButtonStyle,
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('확인'),
                ),
              ],
      ),
    );
  }

  Future<bool?> _showRouteConsentDialog() {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => _DarkDialog(
        icon: Icons.route_rounded,
        title: 'GPS 경로 공유 동의',
        content: const Text(
          '이 운동은 다른 앱이 기록한 GPS 경로를 포함하고 있어요.\n'
          '헬스 커넥트에서 이 운동의 경로 공유를 한 번 허용하면 3D 지도에서 바로 재생할 수 있습니다.',
          style: TextStyle(
              color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('취소',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: _tealButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('경로 불러오기'),
          ),
        ],
      ),
    );
  }

  Future<void> _showInstallDialog() {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => _DarkDialog(
        icon: Icons.health_and_safety_outlined,
        title: '헬스 커넥트가 필요해요',
        content: const Text(
          '이 기기에는 헬스 커넥트 앱이 설치되어 있지 않아요.\n'
          'Google Play에서 헬스 커넥트를 설치하면 삼성 헬스 · Nike Run Club 등의 러닝 기록을 바로 불러올 수 있습니다.',
          style: TextStyle(
              color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('닫기',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: _tealButtonStyle,
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(_healthConnect.openPlayStore());
            },
            child: const Text('Play 스토어 열기'),
          ),
        ],
      ),
    );
  }

  Future<void> _showUpdateDialog() {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => _DarkDialog(
        icon: Icons.system_update_rounded,
        title: '헬스 커넥트 업데이트가 필요해요',
        content: const Text(
          '헬스 커넥트 앱을 최신 버전으로 업데이트한 뒤 다시 시도해 주세요.',
          style: TextStyle(
              color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('닫기',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: _tealButtonStyle,
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(_healthConnect.openPlayStore());
            },
            child: const Text('Play 스토어 열기'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDialog({required String title, required String message}) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => _DarkDialog(
        icon: Icons.info_outline_rounded,
        title: title,
        content: Text(
          message,
          style: const TextStyle(
              color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          FilledButton(
            style: _tealButtonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── 재생 (리플레이) ─────────────────────────

  void _togglePlay() {
    final data = _data;
    if (data == null || data.length < 2) return;

    if (_playing) {
      _pause();
      return;
    }

    if (_index >= data.length - 1) {
      setState(() {
        _index = 0;
        _elapsed = 0;
      });
    }
    setState(() => _playing = true);
    _timer?.cancel();
    _timer = Timer.periodic(_tickInterval, (_) => _tick());
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _playing = false);
  }

  void _tick() {
    final data = _data;
    if (data == null || !_playing) {
      _timer?.cancel();
      return;
    }

    final stepSeconds =
        (_tickInterval.inMilliseconds / 1000.0) * _basePlaybackRate * _speed;
    final next = _elapsed + stepSeconds;

    if (next >= data.totalElapsed) {
      _timer?.cancel();
      setState(() {
        _elapsed = data.totalElapsed;
        _index = data.length - 1;
        _playing = false;
      });
      return;
    }

    _elapsed = next;
    final nextIndex = data.indexAtElapsed(next);
    if (nextIndex != _index) {
      setState(() => _index = nextIndex);
    }
  }

  // ───────────────────────── 실시간 러닝 ─────────────────────────

  /// 달리기 시작 직후 첫 GPS 좌표를 기다려 현재 지역 날씨 + 주의사항 + 시작 멘트를 읽는다.
  /// 네트워크·GPS 가 늦거나 실패하면 기본 시작 멘트만 읽고 달리기를 막지 않는다.
  Future<void> _announceStart(int sessionId, RunGoal? goal) async {
    WeatherReport? report;
    try {
      final position = await _waitForFirstFix();
      if (position != null) {
        report = await _weather.fetch(position.latitude, position.longitude);
      }
    } catch (_) {
      report = null;
    }
    if (!mounted || sessionId != _liveSessionId || !_flow.isRunning) return;
    final start = RunCoach.buildStartMessage(goal: goal);
    final text = report == null
        ? start
        : '${WeatherAdvisory.buildWeatherSpeech(report)} $start';
    await _speak(text);
  }

  /// 시작 직후 첫 GPS 보정을 최대 4초 기다린다. 늦으면 최근 30분 이내 마지막 위치를 쓴다.
  Future<Position?> _waitForFirstFix() async {
    final completer = _firstFixCompleter;
    if (completer == null) return null;
    try {
      return await completer.future.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null &&
            DateTime.now().difference(last.timestamp) <=
                const Duration(minutes: 30)) {
          return last;
        }
      } catch (_) {
        // 마지막 위치를 가져올 수 없으면 날씨 없이 시작 멘트만 읽는다.
      }
      return null;
    }
  }

  /// 음성 안내를 읽는다. (v1.5.0: 음성 안내는 항상 켜져 있다)
  Future<void> _speak(String text, {bool flush = false}) async {
    if (text.trim().isEmpty) return;
    _lastAnnouncement = text;
    if (mounted) setState(() {});
    final result = await _tts.speak(text, flush: flush);
    if (result.ok || result.cancelled || !mounted) return;
    if (mounted) {
      final reason = result.error;
      setState(() {
        _ttsStatus = TtsStatus(
          ready: false,
          korean: _ttsStatus.korean,
          language: _ttsStatus.language,
          state: 'FAILED',
          engine: _ttsStatus.engine,
          enginePackage: _ttsStatus.enginePackage,
          lastError: reason ?? _ttsStatus.lastError,
          mediaVolume: _ttsStatus.mediaVolume,
          mediaVolumeMax: _ttsStatus.mediaVolumeMax,
          voice: _ttsStatus.voice,
        );
      });
    }
    if (!_ttsWarned) {
      _ttsWarned = true;
      _showMessage(
        '음성 안내를 재생하지 못했어요.${result.error == null ? '' : ' (${result.error})'} '
        '시작 화면의 TTS 상태 배지를 확인해 주세요.',
      );
    }
  }

  Future<void> _handleLocationStatus(LiveLocationStatus status) async {
    if (!mounted) return;
    if (status == LiveLocationStatus.serviceDisabled) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => _DarkDialog(
          icon: Icons.location_off_rounded,
          title: '위치 서비스가 꺼져 있어요',
          content: const Text(
            '실시간 러닝을 기록하려면 기기의 위치 서비스(GPS)를 켜 주세요.',
            style: TextStyle(
                color: AppColors.textSecondary, fontSize: 13, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('닫기',
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
            FilledButton(
              style: _tealButtonStyle,
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_liveLocation.openLocationSettings());
              },
              child: const Text('위치 설정 열기'),
            ),
          ],
        ),
      );
      return;
    }
    if (status == LiveLocationStatus.permissionDeniedForever) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => _DarkDialog(
          icon: Icons.location_disabled_rounded,
          title: '위치 권한이 꺼져 있어요',
          content: const Text(
            '실시간 러닝은 위치 권한이 필요해요.\n'
            '앱 설정 > 권한 > 위치에서 위치 접근을 허용해 주세요.',
            style: TextStyle(
                color: AppColors.textSecondary, fontSize: 13, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('닫기',
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
            FilledButton(
              style: _tealButtonStyle,
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_liveLocation.openAppSettings());
              },
              child: const Text('앱 설정 열기'),
            ),
          ],
        ),
      );
      return;
    }
    if (status == LiveLocationStatus.permissionDenied) {
      _showMessage('실시간 러닝을 시작하려면 위치 권한을 허용해 주세요.');
      return;
    }
    _showMessage('위치 권한을 확인하지 못했어요. 다시 시도해 주세요.');
  }

  void _subscribeGps() {
    _gpsSubscription?.cancel();
    _gpsSubscription = _liveLocation.positionStream().listen(
      _onPosition,
      onError: (_) {
        // 일시적인 GPS 오류는 다음 측정값이 들어올 때까지 기다린다.
      },
      cancelOnError: false,
    );
  }

  void _onPosition(Position position) {
    final tracker = _liveTracker;
    if (tracker == null) return;
    final autoPaused = tracker.isAutoPaused && _flow.isPaused;
    // 달리는 중이거나 자동 일시정지 중일 때만 처리한다. (수동 일시정지 중에는 GPS 스트림을 끊었다)
    if (!_flow.isRunning && !autoPaused) return;

    final result = tracker.addPosition(
      LiveSample(
        lat: position.latitude,
        lon: position.longitude,
        ele: position.altitude.isFinite ? position.altitude : 0,
        accuracy: position.accuracy,
        time: position.timestamp,
        heading: position.heading.isFinite && position.heading >= 0
            ? position.heading
            : null,
        speed: position.speed.isFinite && position.speed >= 0
            ? position.speed
            : null,
      ),
    );
    if (autoPaused && !tracker.isPaused) {
      // 자동 일시정지 중에 다시 움직여 자동으로 재개되었다.
      _flow.resume();
      if (mounted) setState(() {});
      unawaited(_speak(RunCoach.resumeSpeech));
    }
    if (!result.accepted) return;

    final point = tracker.lastPoint;
    if (point == null) return;
    final completer = _firstFixCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(position);
    }
    if (mounted) setState(() {});
    _mapKey.currentState?.appendLivePoint(
      lat: point.lat,
      lng: point.lon,
      bearing: tracker.currentBearing,
      kmMarkers: tracker.kmMarkers,
    );
    _announceKmIfCrossed(tracker);
  }

  /// 새 1km 마커를 지났으면 구간 페이스 · 남은 목표 페이스 안내를 음성으로 읽는다.
  void _announceKmIfCrossed(LiveRunTracker tracker) {
    final markers = tracker.kmMarkers;
    if (markers.length <= _announcedKmCount) return;
    _announcedKmCount = markers.length;

    final marker = markers.last;
    final previous = markers.length >= 2 ? markers[markers.length - 2] : null;
    final elapsedAtKm = tracker.elapsed[marker.index];
    final previousElapsed =
        previous == null ? 0.0 : tracker.elapsed[previous.index];
    final split = elapsedAtKm - previousElapsed;
    final feedback = RunCoach.buildKmFeedback(
      km: marker.km,
      splitSeconds: split,
      elapsedSeconds: elapsedAtKm,
      totalDistanceMeters: tracker.totalDistance,
      goal: _goalEnabled ? _goal : null,
    );
    unawaited(_speak(feedback.speech));
  }

  void _startLiveTicker() {
    _liveTimer?.cancel();
    _liveTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted || !_flow.isLive) return;
      final tracker = _liveTracker;
      if (_flow.isRunning &&
          tracker != null &&
          tracker.checkAutoPause(DateTime.now())) {
        // 3초 이상 멈춰 있으면 자동 일시정지한다. GPS 스트림과 타이머는 그대로 두어
        // 다시 움직였을 때 자동으로 재개한다.
        if (_flow.pause()) {
          unawaited(_speak(RunCoach.pauseSpeech, flush: true));
          _pushWearState();
        }
      }
      setState(() {});
      _pushWearState();
    });
  }

  /// 사용자가 직접 누른 일시정지. 이 상태에서는 자동으로 재개하지 않는다.
  Future<void> _pauseLive() async {
    final tracker = _liveTracker;
    if (tracker == null || !_flow.pause()) return;
    tracker.pause(DateTime.now());
    await _gpsSubscription?.cancel();
    _gpsSubscription = null;
    _liveTimer?.cancel();
    _liveTimer = null;
    unawaited(_speak(RunCoach.pauseSpeech, flush: true));
    _pushWearState();
    if (!mounted) return;
    setState(() {});
  }

  /// 일시정지(수동·자동)에서 직접 이어서 달린다.
  Future<void> _resumeLive() async {
    final tracker = _liveTracker;
    if (tracker == null || !_flow.resume()) return;
    tracker.resume(DateTime.now());
    _subscribeGps();
    _startLiveTicker();
    _pushWearState();
    if (!mounted) return;
    setState(() {});
    unawaited(_speak(RunCoach.resumeSpeech));
  }

  Future<void> _finishLive() async {
    final tracker = _liveTracker;
    if (tracker == null || _finishingLive) return;
    if (!_flow.isRunning && !_flow.isPaused) return;

    if (tracker.length < 2) {
      _showMessage('기록된 GPS 지점이 부족해 GPX로 저장할 수 없어요. 조금 더 달린 뒤 저장해 주세요.');
      return;
    }

    setState(() => _finishingLive = true);
    if (_flow.isRunning) {
      tracker.pause(DateTime.now());
    }
    await _gpsSubscription?.cancel();
    _gpsSubscription = null;
    _liveTimer?.cancel();
    _liveTimer = null;

    try {
      final start = tracker.startTime ?? DateTime.now();
      final dir = await getApplicationDocumentsDirectory();
      final runsDir = Directory('${dir.path}/runs');
      await runsDir.create(recursive: true);
      final file = File('${runsDir.path}/${LiveRunTracker.fileNameFor(start)}');
      await file.writeAsString(tracker.buildGpx(), flush: true);

      final runData = tracker.buildRunData();

      // v1.6.0: 완주·저장할 때마다 '내 활동'(activity/run_history.json)에 자동 누적 저장.
      RunRecord? savedRecord;
      List<RunStamp> newStamps = const <RunStamp>[];
      try {
        savedRecord = await _history.addRun(
          runData,
          title: RunRecord.defaultTitleFor(runData.startTime ?? start),
        );
        newStamps = await _syncStamps();
      } catch (_) {
        // 활동 기록 저장 실패가 GPX 저장 · 리플레이를 막지 않게 한다.
      }

      _mapKey.currentState?.endLiveTrack();
      if (!mounted) return;
      _liveSessionId++;
      _firstFixCompleter = null;
      _flow.finishToReplay();
      setState(() {
        _lastSavedGpxPath = file.path;
        _liveTracker = null;
        _currentRecordId = savedRecord?.id;
      });
      // v1.9.0: 워치를 대기 상태로 돌리고, '함께 달리기' 방이 있으면 완주 기록을 바로 동기화한다.
      _pushWearState();
      unawaited(_goalShare.syncAfterRun());

      // 즉시 방금 기록으로 리플레이 모드 전환 + 재생 시작.
      _setData(runData);
      _togglePlay();
      final finishMessage = RunCoach.buildFinishMessage(
        totalDistanceMeters: runData.totalDistance,
        elapsedSeconds: runData.totalElapsed,
        goal: _goalEnabled ? _goal : null,
      );
      unawaited(_speak(finishMessage));
      await _showSavedDialog(
        file.path,
        runData,
        newStamps: newStamps,
        record: savedRecord,
      );
    } on FileSystemException {
      _showMessage('GPX 파일을 저장하지 못했어요.');
      if (mounted) setState(() {});
    } catch (_) {
      _showMessage('GPX 저장에 실패했어요.');
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _finishingLive = false);
    }
  }

  Future<void> _showSavedDialog(
    String path,
    RunData data, {
    List<RunStamp> newStamps = const <RunStamp>[],
    RunRecord? record,
  }) async {
    final fileName = path.split('/').last;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _DarkDialog(
        icon: Icons.flag_rounded,
        title: '러닝 저장 완료',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'GPX 파일과 활동 기록을 앱 문서 폴더에 저장했어요.\n'
              '3D 리플레이로 바로 전환했습니다.',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 13, height: 1.45),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF111923),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'runs/$fileName',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${(data.totalDistance / 1000.0).toStringAsFixed(2)} km · '
                    '${RunData.formatDuration(data.totalElapsed)} · ${data.points.length}개 지점',
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('닫기',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          TextButton.icon(
            key: const ValueKey('saved-gpx-share'),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(_shareGpx(path));
            },
            icon: const Icon(Icons.attach_file_rounded,
                size: 16, color: AppColors.textSecondary),
            label: const Text('GPX 공유',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton.icon(
            key: const ValueKey('saved-share-card'),
            style: _tealButtonStyle,
            onPressed: () {
              Navigator.of(dialogContext).pop();
              final shareRecord = record ?? RunRecord.fromRunData(data);
              unawaited(_openShareCard(shareRecord));
            },
            icon: const Icon(Icons.ios_share_rounded, size: 16),
            label: const Text('공유하기'),
          ),
        ],
      ),
    );
    // 방금 달성한 챌린지가 있으면 게임 퀘스트 보상처럼 "스탬프 획득!" 연출을 띄운다.
    if (newStamps.isNotEmpty && mounted) {
      await showStampEarnedDialog(context, newStamps);
    }
  }

  /// 완주 기록 SNS 공유 카드 화면을 연다 (v1.7.0).
  Future<void> _openShareCard(RunRecord record) async {
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShareCardScreen(record: record),
      ),
    );
  }

  Future<void> _shareGpx([String? path]) async {
    final target = path ?? _lastSavedGpxPath;
    if (target == null) return;
    final file = File(target);
    if (!await file.exists()) {
      _showMessage('공유할 GPX 파일을 찾지 못했어요.');
      return;
    }
    try {
      final name = target.split('/').last;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(target, mimeType: 'application/gpx+xml', name: name)],
          subject: 'SparkRun 러닝 기록 ($name)',
          text: 'SparkRun으로 기록한 실시간 러닝 GPX 파일이에요.',
          title: 'SparkRun GPX 공유',
        ),
      );
    } catch (_) {
      _showMessage('GPX 공유 화면을 열지 못했어요.');
    }
  }

  Future<void> _exitLiveMode() async {
    if (!_flow.isLive || _finishingLive) return;
    final tracker = _liveTracker;
    // v1.7.0: 기록이 없거나 실내 테스트 중이어도 나가기 버튼을 누르면
    // 항상 확인을 받고 저장하지 않고 바로 홈(시작 화면)으로 돌아간다.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _DarkDialog(
        icon: Icons.close_rounded,
        title: '기록을 저장하지 않고 종료할까요?',
        content: const Text(
          '지금까지 기록한 내용은 저장되지 않아요.',
          style: TextStyle(
              color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('계속 달리기',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            key: const ValueKey('live-exit-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.heart,
              foregroundColor: const Color(0xFF14060A),
              textStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('종료'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (_flow.isRunning) {
      tracker?.pause(DateTime.now());
    }
    await _gpsSubscription?.cancel();
    _gpsSubscription = null;
    _liveTimer?.cancel();
    _liveTimer = null;
    _liveSessionId++;
    _firstFixCompleter = null;
    unawaited(_tts.stop());
    _mapKey.currentState?.endLiveTrack();
    if (!mounted) return;
    _flow.exitLive();
    _pushWearState();
    setState(() {
      _liveTracker = null;
      _countdown = null;
      _wearHeartRate = null;
    });
    unawaited(_enterSetup());
  }

  // ───────────────────────── 화면 ─────────────────────────

  @override
  Widget build(BuildContext context) {
    switch (_flow.stage) {
      case RunStage.setup:
        return _buildSetup();
      case RunStage.countdown:
        return _buildCountdown();
      case RunStage.running:
      case RunStage.paused:
        return Scaffold(
          backgroundColor: AppColors.background,
          body: _buildLiveBody(),
        );
      case RunStage.replay:
        return _buildReplay();
    }
  }

  Widget _buildSetup() {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.background,
      drawer: AppMenuDrawer(
        onHome: () {},
        onActivity: _openActivityScreen,
        onChallenges: _openChallengeScreen,
        onGoalShare: _openGoalShareScreen,
        onPickGpx: _pickGpxFile,
        onHealthConnect: _openHealthConnect,
        onLoadSample: _loadSample,
        onWearWatch: _openWearWatchSheet,
      ),
      body: SafeArea(
        child: LiveStartScreen(
          goal: _goal,
          goalMode: _goalEnabled,
          gpsStatus: _gpsStatus,
          busy: _loading,
          map: _buildSetupMap(),
          onMenuTap: () => _scaffoldKey.currentState?.openDrawer(),
          onGoalChanged: (goal) => setState(() => _goal = goal),
          onGoalModeChanged: (goalMode) =>
              setState(() => _goalEnabled = goalMode),
          onGpsTap: _onGpsStatusTap,
          onStart: _onStartPressed,
        ),
      ),
    );
  }

  /// 시작 화면 지도: 현재 위치 마커가 GPS 수신 전에는 주황/회색, 수신 후에는 녹색으로 바뀐다.
  Widget _buildSetupMap() {
    final pos = _probePosition;
    final PreviewMarkerState markerState;
    if (_gpsStatus.checking || !_gpsStatus.ready) {
      markerState = PreviewMarkerState.off;
    } else if (_gpsStatus.hasFix) {
      markerState = PreviewMarkerState.fixed;
    } else {
      markerState = PreviewMarkerState.searching;
    }
    return IgnorePointer(
      child: Map3DView(
        key: _setupMapKey,
        data: null,
        index: 0,
        preview: true,
        previewLocation: PreviewLocation(
          lat: pos?.latitude,
          lng: pos?.longitude,
          state: markerState,
        ),
      ),
    );
  }

  /// 카운트다운 중에는 3D 지도 화면을 뒤에 미리 띄워 두고 전체 화면 오버레이를 덮는다.
  Widget _buildCountdown() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned.fill(child: IgnorePointer(child: _buildLiveBody())),
          Positioned.fill(
            child: CountdownOverlay(
              step: _countdown?.current,
              goal: _goalEnabled ? _goal : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveBody() {
    final tracker = _liveTracker;
    final liveData =
        tracker != null && tracker.length > 0 ? tracker.buildRunData() : null;
    final running = _flow.isRunning;
    final autoPaused = tracker != null && tracker.isAutoPaused && _flow.isPaused;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
        child: Column(
          children: [
            LiveRunHeader(
              running: running,
              loading: _loading,
              onExit: _finishingLive ? null : _exitLiveMode,
            ),
            if (autoPaused) ...[
              const SizedBox(height: 8),
              _buildAutoPauseBanner(),
            ],
            const SizedBox(height: 8),
            _buildLiveHud(tracker),
            const SizedBox(height: 8),
            _buildLiveProgressCard(tracker),
            const SizedBox(height: 8),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(18),
                      ),
                      child: Map3DView(key: _mapKey, data: null, index: 0),
                    ),
                  ),
                  SizedBox(
                    height: 118,
                    child: liveData != null
                        ? ElevationPaceChart(
                            data: liveData,
                            index: liveData.length - 1,
                          )
                        : const _ChartPlaceholder(text: 'GPS 신호를 기다리는 중...'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _buildLiveControls(running),
          ],
        ),
      ),
    );
  }

  /// 자동 일시정지 중임을 알리는 배너. 다시 움직이면 자동으로 이어진다고 안내한다.
  Widget _buildAutoPauseBanner() {
    return Semantics(
      liveRegion: true,
      label: '자동 일시정지, 다시 움직이면 자동으로 이어서 달려요',
      child: Container(
        key: const ValueKey('auto-pause-banner'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2110),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFFC857).withValues(alpha: 0.8)),
        ),
        child: const Row(
          children: [
            Icon(Icons.pause_circle_filled_rounded,
                size: 18, color: Color(0xFFFFC857)),
            SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '자동 일시정지',
                    style: TextStyle(
                      color: Color(0xFFFFC857),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    '3초 이상 멈춰 있어 시간이 멈췄어요 · 다시 움직이면 자동으로 이어서 달려요',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveProgressCard(LiveRunTracker? tracker) {
    final distance = tracker?.totalDistance ?? 0.0;
    final elapsed = (tracker != null && tracker.isStarted)
        ? tracker.elapsedAt(DateTime.now())
        : 0.0;
    final splits =
        tracker == null ? const <KmSplit>[] : KmSplit.fromTracker(tracker);
    if (!_goalEnabled) {
      // 자유 러닝: 목표 카드 대신 거리 · 시간 · 평균 페이스 · 1km 구간 기록 칩.
      return FreeRunCard(
        distanceMeters: distance,
        elapsedSeconds: elapsed,
        splits: splits,
        lastAnnouncement: _lastAnnouncement,
      );
    }
    final progress = GoalProgress.compute(
      goal: _goal,
      goalEnabled: true,
      distanceMeters: distance,
      elapsedSeconds: elapsed,
    );
    return GoalProgressCard(
      progress: progress,
      splits: splits,
      lastAnnouncement: _lastAnnouncement,
    );
  }

  Widget _buildLiveHud(LiveRunTracker? tracker) {
    final hasPoint = tracker != null && tracker.lastPoint != null;
    final distanceKm = tracker == null ? 0.0 : tracker.totalDistance / 1000.0;
    final pace = tracker?.currentPace;
    final elapsed = tracker == null || !tracker.isStarted
        ? 0.0
        : tracker.elapsedAt(DateTime.now());
    return HudCard(
      distance: distanceKm.toStringAsFixed(2),
      pace: pace == null ? '--' : RunData.formatPace(pace),
      elapsed: RunData.formatDuration(elapsed),
      elevation: hasPoint ? tracker.lastPoint!.ele.round().toString() : '--',
      cadence: '--',
      heartRate: _wearHeartRate == null ? '--' : '$_wearHeartRate',
      distanceLabel: '실시간 거리',
      paceLabel: '최근 15초 페이스',
      elapsedLabel: '경과 시간',
      elevationLabel: '현재 고도',
      cadenceLabel: '케이던스',
      heartRateLabel: '심박',
    );
  }

  Widget _buildLiveControls(bool running) {
    final busy = _loading || _finishingLive;
    return Row(
      children: [
        Expanded(
          child: _ActionButton(
            icon: running ? Icons.pause_rounded : Icons.play_arrow_rounded,
            label: running ? '일시정지' : '계속하기',
            onTap: busy ? null : (running ? _pauseLive : _resumeLive),
            filled: !running,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FinishHoldButton(
            enabled: !busy,
            onCompleted: busy ? null : _finishLive,
          ),
        ),
      ],
    );
  }

  Widget _buildReplay() {
    final data = _data;
    final index = data == null ? 0 : _index.clamp(0, data.length - 1);
    final point = data == null ? null : data.points[index];
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          child: Column(
            children: [
              _buildHeader(data),
              const SizedBox(height: 8),
              HudCard(
                distance: data == null
                    ? '0.00'
                    : (data.distances[index] / 1000.0).toStringAsFixed(2),
                pace: data == null
                    ? '0:00'
                    : RunData.formatPace(data.paces[index]),
                elapsed: data == null
                    ? '0:00'
                    : RunData.formatDuration(data.elapsed[index]),
                elevation: point == null ? '0' : point.ele.round().toString(),
                cadence: point == null ? '0' : (point.cadence ?? 0).toString(),
                heartRate: point == null ? '0' : (point.hr ?? 0).toString(),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(18),
                        ),
                        child:
                            Map3DView(key: _mapKey, data: data, index: index),
                      ),
                    ),
                    SizedBox(
                      height: 152,
                      child: data == null
                          ? const _ChartPlaceholder(text: '그래프를 준비하고 있습니다...')
                          : ElevationPaceChart(data: data, index: index),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _buildReplayControls(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(RunData? data) {
    final text =
        data == null ? 'GPX 러닝 기록 · SparkRun' : '${data.title} · ${data.device}';
    return SizedBox(
      height: 24,
      child: Row(
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              color: AppColors.teal,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
              ),
            ),
          ),
          if (data != null && _currentRecordId == null)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Semantics(
                button: true,
                label: '활동에 저장',
                child: InkResponse(
                  key: const ValueKey('replay-save-activity'),
                  onTap: _loading ? null : _saveReplayToActivity,
                  radius: 18,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.bookmark_add_rounded,
                      size: 18,
                      color: AppColors.teal,
                    ),
                  ),
                ),
              ),
            ),
          if (_lastSavedGpxPath != null)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Semantics(
                button: true,
                label: 'GPX 공유',
                child: InkResponse(
                  onTap: () => _shareGpx(),
                  radius: 18,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.ios_share_rounded,
                      size: 18,
                      color: AppColors.teal,
                    ),
                  ),
                ),
              ),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(left: 8),
              child: SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: AppColors.teal,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReplayControls() {
    final hasData = _data != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _RoundIconButton(
              icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              semanticLabel: _playing ? '일시정지' : '재생',
              onTap: hasData ? _togglePlay : null,
              active: _playing,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Row(
                children: [
                  for (final speed in _speeds)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _SpeedChip(
                          label: '${speed}x',
                          selected: _speed == speed,
                          onTap: () => setState(() => _speed = speed),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _ActionButton(
                icon: Icons.folder_open_rounded,
                label: 'GPX 불러오기',
                onTap: _loading ? null : _pickGpxFile,
                filled: false,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _ActionButton(
                icon: Icons.health_and_safety_rounded,
                label: '헬스 커넥트',
                onTap: _loading ? null : _openHealthConnect,
                filled: false,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _ActionButton(
                icon: Icons.sensors_rounded,
                label: '실시간 러닝',
                onTap: _loading ? null : _exitReplay,
                filled: true,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _ActionButton(
                icon: Icons.directions_run_rounded,
                label: '샘플',
                onTap: _loading ? null : _loadSample,
                filled: false,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ChartPlaceholder extends StatelessWidget {
  final String text;

  const _ChartPlaceholder({this.text = '그래프를 준비하고 있습니다...'});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.chartBackgroundTop,
            AppColors.chartBackgroundBottom
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool active;

  const _RoundIconButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: active
            ? AppColors.teal.withValues(alpha: 0.22)
            : AppColors.teal.withValues(alpha: 0.12),
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.teal, width: 1.4),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(
              icon,
              size: 28,
              color: enabled ? AppColors.teal : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SpeedChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '배속 $label',
      child: Material(
        color: selected ? AppColors.teal : const Color(0xFF121A24),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? AppColors.teal
                    : Colors.white.withValues(alpha: 0.10),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected
                    ? const Color(0xFF04141A)
                    : AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.filled,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final foreground = filled ? AppColors.tealBright : AppColors.textPrimary;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: filled
            ? AppColors.teal.withValues(alpha: 0.16)
            : const Color(0xFF111923),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: filled
                    ? AppColors.teal.withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: enabled ? foreground : AppColors.textMuted,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: enabled ? foreground : AppColors.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final ButtonStyle _tealButtonStyle = FilledButton.styleFrom(
  backgroundColor: AppColors.teal,
  foregroundColor: const Color(0xFF04141A),
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
);

class _DarkDialog extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget content;
  final List<Widget> actions;

  const _DarkDialog({
    required this.icon,
    required this.title,
    required this.content,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.cardBorder),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      contentPadding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
      actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      title: Row(
        children: [
          Icon(icon, size: 21, color: AppColors.teal),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(child: content),
      actions: actions,
    );
  }
}

class _RationaleItem extends StatelessWidget {
  final IconData icon;
  final String text;

  const _RationaleItem({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 15, color: AppColors.teal),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
