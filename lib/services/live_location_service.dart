import 'dart:async';
import 'dart:ui' show Color;

import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

/// 실시간 러닝을 시작하기 전에 확인한 위치 권한 · 위치 서비스 상태.
enum LiveLocationStatus {
  /// 위치 권한과 위치 서비스가 모두 준비됨.
  ready,

  /// 기기의 위치 서비스(GPS)가 꺼져 있음.
  serviceDisabled,

  /// 위치 권한이 거부됨 (다시 요청 가능).
  permissionDenied,

  /// 위치 권한이 영구 거부됨 (앱 설정에서 직접 켜야 함).
  permissionDeniedForever,

  /// 권한 확인 중 오류.
  error,
}

/// `geolocator`로 실시간 GPS 스트림을 구독하고,
/// 화면이 꺼져도 측정이 이어지도록 포그라운드 위치 서비스를 켠다.
class LiveLocationService {
  /// Android 14+ 포그라운드 위치 서비스 알림 설정.
  static const ForegroundNotificationConfig foregroundConfig =
      ForegroundNotificationConfig(
    notificationTitle: 'SparkRun 실시간 러닝',
    notificationText: '러닝 경로를 기록하고 있어요',
    notificationChannelName: '실시간 러닝 추적',
    notificationIcon: AndroidResource(name: 'ic_launcher', defType: 'mipmap'),
    enableWakeLock: true,
    setOngoing: true,
    color: Color(0xFF2EE6C5),
  );

  /// 위치 서비스 · 권한을 확인하고, 필요하면 위치·알림 권한을 요청한다.
  Future<LiveLocationStatus> ensureReady() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return LiveLocationStatus.serviceDisabled;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return LiveLocationStatus.permissionDeniedForever;
      }
      if (permission == LocationPermission.denied) {
        return LiveLocationStatus.permissionDenied;
      }

      await _requestNotificationPermission();
      return LiveLocationStatus.ready;
    } catch (_) {
      return LiveLocationStatus.error;
    }
  }

  /// Android 13+ 알림 권한(POST_NOTIFICATIONS)을 요청한다.
  /// 거부해도 측정 자체는 계속되므로 결과를 기다리지 않고 넘어간다.
  Future<void> _requestNotificationPermission() async {
    try {
      final status = await ph.Permission.notification.status;
      if (status.isDenied) {
        await ph.Permission.notification.request();
      }
    } catch (_) {
      // 알림 권한을 요청할 수 없는 기기·버전에서는 무시한다.
    }
  }

  /// 실시간 위치 스트림.
  ///
  /// `bestForNavigation` 정확도, 2m 이동마다 갱신, 포그라운드 알림을 켜서
  /// 화면이 꺼져도 측정이 유지되도록 한다.
  /// (v1.5.0: 자동 일시정지/재개가 3초 안에 감지되도록 4m → 2m 로 줄였다.
  ///  걷는 속도에서도 측정 간격이 3초를 넘지 않게 하기 위함이다.)
  ///
  /// `foregroundNotificationConfig` 를 넘기면 geolocator 플러그인이
  /// 포그라운드 위치 서비스(`FOREGROUND_SERVICE_LOCATION`)를 시작하고
  /// `enableWakeLock: true` 로 PARTIAL_WAKE_LOCK 을 잡아 화면이 꺼져도
  /// CPU 가 잠들지 않고 Dart 위치 이벤트 루프가 계속 돌게 한다.
  Stream<Position> positionStream() {
    return Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: foregroundConfig,
      ),
    );
  }

  /// 시작 화면에서 GPS 수신 상태(정확도)만 확인하는 가벼운 스트림.
  ///
  /// 아직 달리기를 시작하지 않았으므로 포그라운드 서비스/알림은 띄우지 않는다.
  Stream<Position> probeStream() {
    return Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 1,
        intervalDuration: const Duration(seconds: 1),
      ),
    );
  }

  /// 현재 위치 권한 상태를 요청 없이 확인한다.
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  /// 기기의 위치 서비스가 켜져 있는지 확인한다.
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  Future<bool> openAppSettings() => ph.openAppSettings();

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
