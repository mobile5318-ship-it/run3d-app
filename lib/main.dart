import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'models/run_data.dart';
import 'services/gpx_parser.dart';
import 'widgets/elevation_pace_chart.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadSample();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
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
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: filled
                    ? AppColors.teal.withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: enabled ? foreground : AppColors.textMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: enabled ? foreground : AppColors.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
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
