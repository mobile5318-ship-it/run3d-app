import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app_colors.dart';
import '../models/run_data.dart';

/// 중앙 3D 위성 지도 (WebView + MapLibre GL JS + Esri World Imagery).
///
/// `assets/map.html`을 WebView에 올리고, Flutter → JS 방향으로
/// `setRoute(route)` 와 `updateProgress(index)` 를 호출해 경로와 재생 위치를 갱신한다.
class Map3DView extends StatefulWidget {
  final RunData? data;
  final int index;

  const Map3DView({
    super.key,
    required this.data,
    required this.index,
  });

  @override
  State<Map3DView> createState() => _Map3DViewState();
}

class _Map3DViewState extends State<Map3DView> {
  WebViewController? _controller;
  bool _pageReady = false;
  int? _lastSentDataId;
  int? _lastSentIndex;
  bool _sending = false;
  bool _pendingSync = false;
  String? _errorMessage;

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
            _sync(force: true);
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
        _sync(force: true);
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

  @override
  void didUpdateWidget(covariant Map3DView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.data, widget.data)) {
      _lastSentDataId = null;
      _lastSentIndex = null;
    }
    _sync();
  }

  void _sync({bool force = false}) {
    final controller = _controller;
    final data = widget.data;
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

  Future<void> _send(String js) async {
    final controller = _controller;
    if (controller == null) return;
    if (_sending) {
      _pendingSync = true;
      return;
    }
    _sending = true;
    try {
      await controller.runJavaScript(js);
    } catch (_) {
      // 페이지가 아직 준비되지 않은 경우 등은 다음 동기화에서 다시 시도한다.
    }
    _sending = false;
    if (_pendingSync) {
      _pendingSync = false;
      final data = widget.data;
      if (data != null && _lastSentIndex != widget.index) {
        _lastSentIndex = widget.index;
        await _send('window.updateProgress(${widget.index});');
      }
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
