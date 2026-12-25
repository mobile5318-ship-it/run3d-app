import 'package:flutter/services.dart';

import '../models/health_session.dart';
import 'health_permission_policy.dart';

/// 헬스 커넥트를 쓸 수 있는지.
enum HealthConnectAvailability {
  /// 바로 사용 가능.
  available,

  /// 헬스 커넥트 앱 업데이트가 필요함.
  updateRequired,

  /// 미설치(또는 지원하지 않는 기기).
  unavailable,
}

/// 헬스 커넥트 요청 실패를 사용자 문구와 함께 전달하는 예외.
class HealthConnectException implements Exception {
  final String message;

  const HealthConnectException(this.message);

  @override
  String toString() => message;
}

/// 헬스 커넥트 권한 상태.
///
/// 네이티브 `checkPermissions` 가 돌려준 현재 허용된 권한 목록을 담는다.
/// 핵심 권한([HealthPermissionPolicy.required])이 이미 허용되어 있으면
/// 앱 안의 권한 안내와 시스템 권한 화면을 다시 띄우지 않는다.
class HealthPermissionStatus {
  final Set<String> granted;

  const HealthPermissionStatus({required this.granted});

  /// 아직 허용되지 않은 핵심 권한이 있는지 (= 권한 요청이 필요한지).
  bool get needsRequest => HealthPermissionPolicy.needsRequest(granted);

  /// 핵심 권한이 모두 허용되었는지.
  bool get hasRequired => HealthPermissionPolicy.hasRequired(granted);

  /// 아직 허용되지 않은 요청 가능 권한(핵심 + 선택).
  Set<String> get missingRequestable =>
      HealthPermissionPolicy.missingRequestable(granted);

  /// 네이티브 map 에서 파싱. 알 수 없으면 빈 목록(요청 필요)으로 본다.
  factory HealthPermissionStatus.fromPlatform(Object? raw) {
    if (raw is Map) {
      final list = raw['granted'];
      if (list is List) {
        return HealthPermissionStatus(
          granted: list.whereType<String>().toSet(),
        );
      }
    }
    return const HealthPermissionStatus(granted: <String>{});
  }
}

/// Android 네이티브(`com.run3d.run3d/health_connect` 채널)와 통신하는 헬스 커넥트 서비스.
class HealthConnectService {
  static const MethodChannel defaultChannel =
      MethodChannel('com.run3d.run3d/health_connect');

  final MethodChannel _channel;

  HealthConnectService({MethodChannel? channel}) : _channel = channel ?? defaultChannel;

  /// 네이티브에서 보내는 `showRationale` 호출을 받을 핸들러를 등록한다.
  void setMethodCallHandler(Future<dynamic> Function(MethodCall call)? handler) {
    _channel.setMethodCallHandler(handler);
  }

  Future<HealthConnectAvailability> checkAvailability() async {
    try {
      final status = await _channel.invokeMethod<String>('checkAvailability');
      switch (status) {
        case 'available':
          return HealthConnectAvailability.available;
        case 'update_required':
          return HealthConnectAvailability.updateRequired;
        default:
          return HealthConnectAvailability.unavailable;
      }
    } on MissingPluginException {
      return HealthConnectAvailability.unavailable;
    } on PlatformException {
      return HealthConnectAvailability.unavailable;
    }
  }

  /// 현재 허용된 헬스 커넥트 권한을 확인한다. (시스템 권한 화면을 띄우지 않음)
  ///
  /// 이미 허용한 권한을 매번 다시 요청하지 않도록 먼저 이 메서드로 확인한다.
  Future<HealthPermissionStatus> checkPermissions() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('checkPermissions');
      return HealthPermissionStatus.fromPlatform(raw);
    } on MissingPluginException {
      return const HealthPermissionStatus(granted: <String>{});
    } on PlatformException {
      return const HealthPermissionStatus(granted: <String>{});
    }
  }

  /// 읽기 권한(운동 세션·심박·속도·거리)을 요청하고, 핵심 권한이 허용되었는지 돌려준다.
  /// 핵심 권한이 이미 허용되어 있으면 시스템 권한 화면을 띄우지 않고 바로 true 를 돌려준다.
  Future<bool> requestPermissions() async {
    return await _invoke<bool>('requestPermissions') ?? false;
  }

  /// 최근 [days]일 운동 세션 목록 (최신순).
  Future<List<HealthSession>> fetchSessions({int days = 30}) async {
    final raw = await _invoke<List<dynamic>>('getSessions', {'days': days});
    if (raw == null) return <HealthSession>[];
    return raw
        .whereType<Map>()
        .map(HealthSession.fromMap)
        .toList();
  }

  /// 운동 세션 하나의 경로·심박·속도·거리를 읽는다.
  Future<HealthSessionDetail> fetchSessionDetail(
    String sessionId, {
    HealthSession? session,
  }) async {
    final raw = await _invoke<Map>('getSessionDetail', {'id': sessionId});
    if (raw == null) {
      throw const HealthConnectException('운동 기록을 불러오지 못했습니다.');
    }
    return HealthSessionDetail.fromMap(raw, fallbackSession: session);
  }

  /// 다른 앱이 기록한 운동의 GPS 경로 공유에 동의하는 시스템 대화상자를 띄운다.
  /// 동의하면 true.
  Future<bool> requestRouteConsent(String sessionId) async {
    return await _invoke<bool>('requestRouteConsent', {'id': sessionId}) ?? false;
  }

  /// 헬스 커넥트 권한 화면의 개인정보 처리방침 링크로 앱이 열렸는지 확인하고 초기화한다.
  Future<bool> consumeRationaleRequest() async {
    try {
      return await _channel.invokeMethod<bool>('consumeRationaleRequest') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Google Play의 헬스 커넥트 설치/업데이트 화면을 연다.
  Future<void> openPlayStore() async {
    try {
      await _channel.invokeMethod<void>('openPlayStore');
    } on MissingPluginException {
      // 지원하지 않는 플랫폼에서는 무시한다.
    } on PlatformException {
      // 스토어를 열 수 없으면 무시한다.
    }
  }

  Future<T?> _invoke<T>(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      throw const HealthConnectException('이 기기에서는 헬스 커넥트를 지원하지 않습니다.');
    } on PlatformException catch (e) {
      throw HealthConnectException(e.message ?? '헬스 커넥트 요청을 처리하지 못했습니다.');
    }
  }
}
