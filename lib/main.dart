import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'models/health_session.dart';
import 'models/run_data.dart';
import 'services/gpx_parser.dart';
import 'services/health_connect_service.dart';
import 'services/health_run_mapper.dart';
import 'widgets/elevation_pace_chart.dart';
import 'widgets/health_session_sheet.dart';
import 'widgets/hud_card.dart';
import 'widgets/map_3d_view.dart';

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
      title: 'Run3D',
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

class _RunScreenState extends State<RunScreen> {
  /// 1x 재생 속도: 실제 1초에 러닝 60초를 재생한다.
  static const double _basePlaybackRate = 60.0;
  static const Duration _tickInterval = Duration(milliseconds: 50);
  static const List<int> _speeds = [1, 2, 4, 8];

  RunData? _data;
  int _index = 0;
  double _elapsed = 0; // 재생 위치(러닝 경과 초)
  int _speed = 1;
  bool _playing = false;
  bool _loading = false;
  Timer? _timer;
  final HealthConnectService _healthConnect = HealthConnectService();
  bool _rationaleDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _healthConnect.setMethodCallHandler((call) async {
      if (call.method == 'showRationale') {
        unawaited(_handleRationaleIntent());
      }
      return null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadSample();
    });
    unawaited(_checkPendingRationale());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _healthConnect.setMethodCallHandler(null);
    super.dispose();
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

  Future<void> _loadSample() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final content = await rootBundle.loadString('assets/sample_run.gpx');
      final data = GpxParser.parse(content, fileName: 'sample_run.gpx');
      if (!mounted) return;
      _setData(data);
    } on GpxParseException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('샘플 러닝을 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
      _setData(data);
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
            style: const TextStyle(color: Color(0xFF04141A), fontSize: 13, fontWeight: FontWeight.w700),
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

    // 권한 요청 전에 앱 안에서 어떤 데이터를 왜 읽는지 먼저 설명한다.
    final proceed = await _showRationaleDialog(allowRequest: true);
    if (proceed != true || !mounted) return;

    setState(() => _loading = true);
    try {
      final granted = await _healthConnect.requestPermissions();
      if (!mounted) return;
      if (!granted) {
        await _showDialog(
          title: '헬스 커넥트 권한이 필요해요',
          message: '운동 기록을 불러오려면 헬스 커넥트에서 운동 세션 · GPS 경로 · 심박 · 속도 · 거리 읽기 권한을 허용해 주세요.\n'
              '권한은 헬스 커넥트 앱 > 내 건강 앱 > Run3D에서 언제든 바꿀 수 있습니다.',
        );
        return;
      }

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
    var detail = await _healthConnect.fetchSessionDetail(session.id, session: session);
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
      detail = await _healthConnect.fetchSessionDetail(session.id, session: session);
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
        _setData(data);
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
            _RationaleItem(icon: Icons.directions_run_rounded, text: '운동 기록: 운동 종류 · 시작/종료 시각'),
            _RationaleItem(icon: Icons.route_rounded, text: 'GPS 경로: 위도 · 경도 · 고도'),
            _RationaleItem(icon: Icons.favorite_rounded, text: '심박: 운동 중 심박수'),
            _RationaleItem(icon: Icons.speed_rounded, text: '속도 · 거리: 페이스 · 누적 거리'),
            SizedBox(height: 12),
            Text(
              'Run3D는 선택한 운동을 기기 안에서만 3D 지도로 보여 주며, 어떤 기록도 외부로 전송하거나 저장하지 않습니다.\n'
              '권한은 헬스 커넥트 앱 > 내 건강 앱 > Run3D에서 언제든 바꿀 수 있습니다.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.45),
            ),
          ],
        ),
        actions: allowRequest
            ? [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('닫기', style: TextStyle(color: AppColors.textSecondary)),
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
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('취소', style: TextStyle(color: AppColors.textSecondary)),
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
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('닫기', style: TextStyle(color: AppColors.textSecondary)),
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
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('닫기', style: TextStyle(color: AppColors.textSecondary)),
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
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.45),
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

  @override
  Widget build(BuildContext context) {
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
                pace: data == null ? '0:00' : RunData.formatPace(data.paces[index]),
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
                        child: Map3DView(data: data, index: index),
                      ),
                    ),
                    SizedBox(
                      height: 152,
                      child: data == null
                          ? const _ChartPlaceholder()
                          : ElevationPaceChart(data: data, index: index),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _buildControls(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(RunData? data) {
    final text = data == null
        ? 'GPX 러닝 기록 · Run3D'
        : '${data.title} · ${data.device}';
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

  Widget _buildControls() {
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
            const SizedBox(width: 8),
            Expanded(
              child: _ActionButton(
                icon: Icons.health_and_safety_rounded,
                label: '헬스 커넥트',
                onTap: _loading ? null : _openHealthConnect,
                filled: false,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ActionButton(
                icon: Icons.directions_run_rounded,
                label: '샘플 러닝 테스트',
                onTap: _loading ? null : _loadSample,
                filled: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ChartPlaceholder extends StatelessWidget {
  const _ChartPlaceholder();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.chartBackgroundTop, AppColors.chartBackgroundBottom],
        ),
      ),
      alignment: Alignment.center,
      child: const Text(
        '그래프를 준비하고 있습니다...',
        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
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
                color: selected ? const Color(0xFF04141A) : AppColors.textSecondary,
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
