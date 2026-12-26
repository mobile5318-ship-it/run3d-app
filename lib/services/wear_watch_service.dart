import 'dart:async';

import 'package:flutter/services.dart';

/// 워치 앱에서 폰으로 보내는 러닝 명령 (`/sparkrun/cmd`).
enum WearCommand { start, pause, resume, stop }

/// 명령 문자열을 [WearCommand] 로 바꾼다. 알 수 없으면 null.
WearCommand? parseWearCommand(String? raw) {
  return switch (raw?.trim().toLowerCase()) {
    'start' => WearCommand.start,
    'pause' => WearCommand.pause,
    'resume' || 'continue' => WearCommand.resume,
    'stop' => WearCommand.stop,
    _ => null,
  };
}

extension WearCommandLabel on WearCommand {
  /// 화면 표시용 이름.
  String get label => switch (this) {
        WearCommand.start => '시작',
        WearCommand.pause => '일시정지',
        WearCommand.resume => '재개',
        WearCommand.stop => '종료',
      };
}

/// 폰에 연결된 Wear OS 기기(갤럭시 워치) 한 대.
class WearWatchInfo {
  final String id;
  final String displayName;
  final bool nearby;

  const WearWatchInfo({
    required this.id,
    required this.displayName,
    this.nearby = true,
  });

  static WearWatchInfo? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    if (id == null || id.isEmpty) return null;
    final name = raw['displayName']?.toString().trim();
    return WearWatchInfo(
      id: id,
      displayName: (name == null || name.isEmpty) ? 'Galaxy Watch' : name,
      nearby: raw['nearby'] == true,
    );
  }
}

/// 폰 → 워치로 보내는 실시간 러닝 상태 (`/sparkrun/state`).
class WearRunState {
  /// `idle` · `countdown` · `running` · `paused` · `finished`
  final String status;
  final double distanceMeters;
  final double elapsedSeconds;

  /// 최근 15초 페이스(초/km). 계산 전이면 null.
  final double? paceSecondsPerKm;

  /// 심박수 (워치 센서 또는 폰 기록). 없으면 null.
  final int? heartRate;

  const WearRunState({
    this.status = 'idle',
    this.distanceMeters = 0,
    this.elapsedSeconds = 0,
    this.paceSecondsPerKm,
    this.heartRate,
  });

  bool get isActive => status == 'running' || status == 'paused';

  Map<String, dynamic> toMap() {
    return {
      'status': status,
      'distanceMeters': double.parse(distanceMeters.toStringAsFixed(2)),
      'elapsedSeconds': double.parse(elapsedSeconds.toStringAsFixed(1)),
      'paceSecondsPerKm': paceSecondsPerKm,
      'heartRate': heartRate,
    };
  }
}

WearRunState? parseWearRunState(Object? raw) {
  if (raw is! Map) return null;
  double readDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0;
    return 0;
  }

  int? readInt(Object? v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  return WearRunState(
    status: raw['status']?.toString() ?? 'idle',
    distanceMeters: readDouble(raw['distanceMeters']),
    elapsedSeconds: readDouble(raw['elapsedSeconds']),
    paceSecondsPerKm: raw['paceSecondsPerKm'] == null
        ? null
        : readDouble(raw['paceSecondsPerKm']),
    heartRate: readInt(raw['heartRate']),
  );
}

/// 삼성 갤럭시 워치(Wear OS) 컴패니언 연동 서비스 (v1.9.0).
///
/// 네이티브 `WearSyncBridge.kt` 와 MethodChannel
/// `com.run3d.run3d/wear` 로 통신한다.
/// - `getConnectedWatch` : 연결된 워치 목록
/// - `sendRunState`      : 폰 러닝 상태(상태·거리·시간·페이스·심박수)를 워치로 전송
/// - `requestPing`       : 워치 앱에 핑 요청
/// - 수신: `onWatchCommand`(start/pause/resume/stop) · `onWatchHeartRate`(심박수)
class WearWatchService {
  static const String channelName = 'com.run3d.run3d/wear';

  final MethodChannel _channel;
  final StreamController<WearCommand> _commands =
      StreamController<WearCommand>.broadcast();
  final StreamController<int> _heartRates = StreamController<int>.broadcast();
  bool _attached = false;

  /// 마지막으로 워치에 상태를 보낸 시각.
  DateTime? lastStateSentAt;

  /// 마지막으로 워치에서 받은 명령.
  WearCommand? lastCommand;
  DateTime? lastCommandAt;

  /// 마지막으로 워치에서 받은 심박수.
  int? lastHeartRate;
  DateTime? lastHeartRateAt;

  WearWatchService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  Stream<WearCommand> get commands => _commands.stream;
  Stream<int> get heartRates => _heartRates.stream;

  /// 네이티브 수신 핸들러를 등록한다. (앱 시작 시 한 번)
  void attach() {
    if (_attached) return;
    _attached = true;
    _channel.setMethodCallHandler(_handleCall);
  }

  Future<Object?> _handleCall(MethodCall call) async {
    final args = call.arguments;
    switch (call.method) {
      case 'onWatchCommand':
        final raw = args is Map ? args['cmd']?.toString() : args?.toString();
        final command = parseWearCommand(raw);
        if (command != null) {
          lastCommand = command;
          lastCommandAt = DateTime.now();
          if (!_commands.isClosed) _commands.add(command);
        }
        break;
      case 'onWatchHeartRate':
        final raw = args is Map ? args['bpm'] : args;
        final bpm = raw is num
            ? raw.toInt()
            : int.tryParse(raw?.toString() ?? '');
        if (bpm != null && bpm >= 30 && bpm <= 250) {
          lastHeartRate = bpm;
          lastHeartRateAt = DateTime.now();
          if (!_heartRates.isClosed) _heartRates.add(bpm);
        }
        break;
    }
    return null;
  }

  /// 폰에 연결된 워치 목록. 플러그인/네이티브가 없거나 오류면 빈 목록.
  Future<List<WearWatchInfo>> getConnectedWatch() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('getConnectedWatch');
      if (raw is! List) return const [];
      return raw.map(WearWatchInfo.fromMap).whereType<WearWatchInfo>().toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// 실시간 러닝 상태를 워치로 보낸다. 실제로 전달된 워치 수를 돌려준다.
  Future<int> sendRunState(WearRunState state) async {
    try {
      final sent = await _channel.invokeMethod<int>('sendRunState', state.toMap());
      if (sent != null && sent > 0) {
        lastStateSentAt = DateTime.now();
      }
      return sent ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0;
    } catch (_) {
      return 0;
    }
  }

  /// 워치 앱에 핑을 보낸다. 전달된 워치 수를 돌려준다.
  Future<int> requestPing() async {
    try {
      final sent = await _channel.invokeMethod<int>('requestPing');
      return sent ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0;
    } catch (_) {
      return 0;
    }
  }

  void dispose() {
    if (_attached) {
      _channel.setMethodCallHandler(null);
      _attached = false;
    }
    _commands.close();
    _heartRates.close();
  }
}
