import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/gps_status.dart';

void main() {
  group('GPS 상태 문구', () {
    test('권한 · 서비스가 준비되지 않으면 안내와 행동 힌트를 보여 준다', () {
      const checking = GpsStatus(checking: true);
      expect(checking.label, 'GPS 상태 확인 중...');
      expect(checking.actionHint, isNull);
      expect(checking.ready, false);

      const serviceOff =
          GpsStatus(serviceEnabled: false, permissionGranted: true);
      expect(serviceOff.label, '위치 서비스가 꺼져 있어요');
      expect(serviceOff.actionHint, '탭하여 위치 설정 열기');
      expect(serviceOff.ready, false);

      const denied = GpsStatus(serviceEnabled: true, permissionGranted: false);
      expect(denied.label, '위치 권한이 필요해요');
      expect(denied.actionHint, '탭하여 위치 권한 허용');

      const deniedForever = GpsStatus(
        serviceEnabled: true,
        permissionGranted: false,
        permissionDeniedForever: true,
      );
      expect(deniedForever.label, '위치 권한이 꺼져 있어요 (앱 설정)');
      expect(deniedForever.actionHint, '탭하여 앱 설정 열기');
    });

    test('수신 전에는 "GPS 수신 중..." 이다', () {
      const searching =
          GpsStatus(serviceEnabled: true, permissionGranted: true);
      expect(searching.hasFix, false);
      expect(searching.quality, GpsFixQuality.searching);
      expect(searching.label, 'GPS 수신 중...');
      expect(searching.actionHint, '야외에서 GPS 신호를 받는 중이에요');
      expect(searching.ready, true);
    });

    test('정확도 25m 이하면 "GPS 연결됨 (정확도 Xm)" 로 표시한다', () {
      const good = GpsStatus(
        serviceEnabled: true,
        permissionGranted: true,
        accuracyMeters: 6.4,
      );
      expect(good.hasFix, true);
      expect(good.quality, GpsFixQuality.good);
      expect(good.label, 'GPS 연결됨 (정확도 6m)');
      expect(good.actionHint, isNull);

      const boundary = GpsStatus(
        serviceEnabled: true,
        permissionGranted: true,
        accuracyMeters: 25.0,
      );
      expect(boundary.quality, GpsFixQuality.good);
      expect(boundary.label, 'GPS 연결됨 (정확도 25m)');
    });

    test('정확도가 25m를 넘으면 신호 약함으로 표시한다', () {
      const weak = GpsStatus(
        serviceEnabled: true,
        permissionGranted: true,
        accuracyMeters: 48.6,
      );
      expect(weak.quality, GpsFixQuality.weak);
      expect(weak.label, 'GPS 연결됨 · 정확도 49m (신호 약함)');
    });
  });

  group('GPS 상태 갱신', () {
    test('withAccuracy 는 준비된 상태에서만 정확도를 반영한다', () {
      const searching =
          GpsStatus(serviceEnabled: true, permissionGranted: true);
      final fixed = searching.withAccuracy(8.2);
      expect(fixed.accuracyMeters, 8.2);
      expect(fixed.label, 'GPS 연결됨 (정확도 8m)');

      const denied = GpsStatus(serviceEnabled: true, permissionGranted: false);
      expect(denied.withAccuracy(5.0).accuracyMeters, isNull);

      // NaN 이나 음수는 무시한다.
      expect(fixed.withAccuracy(double.nan).accuracyMeters, 8.2);
      expect(fixed.withAccuracy(-1).accuracyMeters, 8.2);
    });

    test('copyWith(clearAccuracy) 로 수신 기록을 지운다', () {
      const fixed = GpsStatus(
        serviceEnabled: true,
        permissionGranted: true,
        accuracyMeters: 10,
      );
      final cleared = fixed.copyWith(clearAccuracy: true);
      expect(cleared.hasFix, false);
      expect(cleared.label, 'GPS 수신 중...');
    });

    test('같은 값이면 동등하다', () {
      const a = GpsStatus(
        serviceEnabled: true,
        permissionGranted: true,
        accuracyMeters: 12,
      );
      const b = GpsStatus(
        serviceEnabled: true,
        permissionGranted: true,
        accuracyMeters: 12,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });
}
