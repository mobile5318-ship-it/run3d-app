import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app_colors.dart';
import '../models/run_data.dart';

/// 시작 화면 지도에 표시하는 현재 위치 마커 상태.
///
/// - [off]: 위치 권한/서비스가 없어 위치를 얻지 못함 (회색 마커)
/// - [searching]: GPS 수신 중 (주황색 마커)
/// - [fixed]: GPS 수신 완료 (녹색 마커)
enum PreviewMarkerState { off, searching, fixed }

/// 시작 화면 미리보기 위치와 마커 상태.
class PreviewLocation {
  /// 현재 위도. 아직 GPS 측정값이 없으면 null.
  final double? lat;

  /// 현재 경도.
  final double? lng;

  /// 마커 상태 (회색 · 주황 · 녹색).
  final PreviewMarkerState state;

  const PreviewLocation({
    this.lat,
    this.lng,
    this.state = PreviewMarkerState.searching,
  });

  String get stateName => switch (state) {
        PreviewMarkerState.off => 'off',
        PreviewMarkerState.searching => 'searching',
        PreviewMarkerState.fixed => 'fixed',
      };

  @override
  bool operator ==(Object other) {
    return other is PreviewLocation &&
        other.lat == lat &&
        other.lng == lng &&
        other.state == state;
  }

  @override
  int get hashCode => Object.hash(lat, lng, state);
}

/// 중앙 3D 위성 지도 (WebView + MapLibre GL JS + Esri World Imagery).
///
/// `assets/map.html`을 WebView에 올리고, Flutter → JS 방향으로
/// `setRoute(route)` / `updateProgress(index)` 로 리플레이 경로를 갱신한다.
///
/// 실시간 러닝 중에는 [Map3DViewState.startLiveTrack] ·
/// [Map3DViewState.appendLivePoint] · [Map3DViewState.endLiveTrack] 으로
/// JS의 `startLiveTrack()` / `appendLivePoint(lat, lng, bearing, kmMarkers)` 를
/// 호출해 현재 위치를 따라가는 라이브 3D 추적을 그린다.
class Map3DView extends StatefulWidget {
  final RunData? data;
  final int index;

  /// true 면 경로 없이 현재 위치 마커만 보여 주는 시작 화면 미리보기 모드로 동작한다.
  final bool preview;

  /// 미리보기 모드에서 지도에 표시할 현재 위치와 마커 색상 상태.
  final PreviewLocation? previewLocation;

  const Map3DView({
    super.key,
    required this.data,
    required this.index,
    this.preview = false,
    this.previewLocation,
  });

  @override
  State<Map3DView> createState() => Map3DViewState();
}

class Map3DViewState extends State<Map3DView> {
  WebViewController? _controller;
  bool _pageReady = false;
  bool _styleReady = false;
  int? _lastSentDataId;
  int? _lastSentIndex;
  String? _errorMessage;

  final List<String> _queue = <String>[];
  bool _draining = false;

  // 실시간 라이브 추적 상태
  bool _liveMode = false;
  bool _liveStarted = false;
  String? _lastLivePointJs;

  // 시작 화면 미리보기 상태
  bool _previewStarted = false;
  String? _lastPreviewJs;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Future<void> _initController() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.mapBackground)
      ..addJavaScriptChannel('Run3DBridge', onMessageReceived: _onBridgeMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageReady = true;
            _handlePageReady();
          },
        ),
      );

    String html;
    try {
      html = await rootBundle.loadString('assets/map.html');
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = '지도 페이지를 불러오지 못했습니다.');
      }
      return;
    }
    if (!mounted) return;

    setState(() => _controller = controller);

    // file:// 대신 https origin으로 올려 MapLibre의 Web Worker(blob:)가 동작하게 한다.
    unawaited(controller.loadHtmlString(html, baseUrl: 'https://run3d.local/'));
  }

  void _onBridgeMessage(JavaScriptMessage message) {
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map) return;
      final type = decoded['type'];
      if (type == 'ready') {
        _pageReady = true;
        _styleReady = true;
        _handlePageReady();
      } else if (type == 'error') {
        final text = decoded['message']?.toString() ?? '지도를 불러오지 못했습니다.';
        if (mounted) setState(() => _errorMessage = text);
      } else if (type == 'ok') {
        if (_errorMessage != null && mounted) {
          setState(() => _errorMessage = null);
        }
      }
    } catch (_) {
      // 무시: 알 수 없는 메시지
    }
  }

  void _handlePageReady() {
    if (widget.preview) {
      _maybeSendPreviewStart();
      return;
    }
    if (_liveMode) {
      _maybeSendLiveStart();
    } else {
      _sync(force: true);
    }
  }

  // ───────────────────────── 시작 화면 미리보기 ─────────────────────────

  void _maybeSendPreviewStart() {
    if (!widget.preview || !_pageReady || !_styleReady || _previewStarted) {
      return;
    }
    _previewStarted = true;
    _send('window.startPreview();');
    _sendPreviewUpdate(force: true);
  }

  /// 현재 위치와 마커 상태(회색 · 주황 · 녹색)를 JS로 보낸다.
  void _sendPreviewUpdate({bool force = false}) {
    if (!widget.preview || !_previewStarted) return;
    final loc = widget.previewLocation ?? const PreviewLocation();
    final lat = loc.lat == null ? 'null' : _num(loc.lat!);
    final lng = loc.lng == null ? 'null' : _num(loc.lng!);
    final js = 'window.updatePreviewLocation($lat, $lng, '
        '${jsonEncode(loc.stateName)});';
    if (!force && js == _lastPreviewJs) return;
    _lastPreviewJs = js;
    _send(js);
  }

  // ───────────────────────── 라이브 추적 (공개 API) ─────────────────────────

  /// 지도를 라이브 추적 모드로 초기화한다. (JS `startLiveTrack()`)
  void startLiveTrack() {
    _liveMode = true;
    _liveStarted = false;
    _lastLivePointJs = null;
    _lastSentDataId = null;
    _lastSentIndex = null;
    _queue.clear();
    _maybeSendLiveStart();
  }

  /// 승인된 GPS 지점을 라이브 경로에 추가한다.
  /// (JS `appendLivePoint(lat, lng, bearing, kmMarkers)`)
  void appendLivePoint({
    required double lat,
    required double lng,
    required double bearing,
    required List<KmMarker> kmMarkers,
  }) {
    if (!_liveMode) return;
    final kmJson = jsonEncode([
      for (final marker in kmMarkers) [marker.km, marker.lat, marker.lon],
    ]);
    final js = 'window.appendLivePoint('
        '${_num(lat)}, ${_num(lng)}, ${_num(bearing)}, $kmJson);';
    _lastLivePointJs = js;
    if (_liveStarted && _styleReady) {
      _send(js);
    } else {
      _maybeSendLiveStart();
    }
  }

  /// 라이브 추적을 끝내고 일반 리플레이 동기화로 돌아간다.
  void endLiveTrack() {
    _liveMode = false;
    _liveStarted = false;
    _lastLivePointJs = null;
    _lastSentDataId = null;
    _lastSentIndex = null;
  }

  void _maybeSendLiveStart() {
    if (!_liveMode || !_pageReady || !_styleReady || _liveStarted) return;
    _liveStarted = true;
    _send('window.startLiveTrack();');
    final last = _lastLivePointJs;
    if (last != null) _send(last);
  }

  static String _num(double value) => value.isFinite ? value.toStringAsFixed(7) : '0';

  // ───────────────────────── 리플레이 동기화 ─────────────────────────

  @override
  void didUpdateWidget(covariant Map3DView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preview) {
      if (oldWidget.previewLocation != widget.previewLocation) {
        _sendPreviewUpdate();
      }
      return;
    }
    if (!identical(oldWidget.data, widget.data)) {
      _lastSentDataId = null;
      _lastSentIndex = null;
    }
    if (_liveMode) return;
    _sync();
  }

  void _sync({bool force = false}) {
    final controller = _controller;
    final data = widget.data;
    if (_liveMode) return;
    if (controller == null || !_pageReady || data == null || data.length == 0) {
      return;
    }

    final dataId = identityHashCode(data);
    if (force || _lastSentDataId != dataId) {
      _lastSentDataId = dataId;
      final index = widget.index.clamp(0, data.length - 1);
      _lastSentIndex = index;
      _send(
        'window.setRoute(${jsonEncode(_buildRoutePayload(data))});'
        'window.updateProgress($index);',
      );
      return;
    }

    if (_lastSentIndex != widget.index) {
      _lastSentIndex = widget.index;
      _send('window.updateProgress(${widget.index});');
    }
  }

  /// JS 명령을 순서대로 하나씩 보낸다. (라이브 지점이 연달아 와도 누락되지 않게 큐 사용)
  void _send(String js) {
    if (_controller == null) return;
    _queue.add(js);
    unawaited(_drainQueue());
  }

  Future<void> _drainQueue() async {
    if (_draining) return;
    _draining = true;
    try {
      while (_queue.isNotEmpty) {
        final controller = _controller;
        if (controller == null) break;
        final js = _queue.removeAt(0);
        try {
          await controller.runJavaScript(js);
        } catch (_) {
          // 페이지가 아직 준비되지 않은 경우 등은 다음 동기화에서 다시 시도한다.
        }
      }
    } finally {
      _draining = false;
    }
  }

  Map<String, dynamic> _buildRoutePayload(RunData data) {
    return {
      'title': data.title,
      'total': data.totalDistance,
      'points': [
        for (var i = 0; i < data.length; i++)
          [data.points[i].lat, data.points[i].lon, data.bearings[i], data.distances[i]],
      ],
      'km': [
        for (final marker in data.kmMarkers) [marker.km, marker.lat, marker.lon],
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return ColoredBox(
      color: AppColors.mapBackground,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (controller != null)
            WebViewWidget(controller: controller)
          else
            const Center(
              child: SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.teal,
                ),
              ),
            ),
          if (_errorMessage != null)
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xCC7F1D1D),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
