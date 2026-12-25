import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/health_connect_service.dart';
import 'package:run3d/services/health_permission_policy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.run3d.run3d/health_connect');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('헬스 커넥트 권한 판별 규칙 (반복 권한 요청 원인 수정)', () {
    test('운동 세션(READ_EXERCISE)이 있으면 선택 권한이 빠져 있어도 다시 묻지 않는다', () {
      final granted = <String>{HealthPermissionPolicy.readExercise};
      expect(HealthPermissionPolicy.hasRequired(granted), isTrue);
      expect(HealthPermissionPolicy.needsRequest(granted), isFalse);
      expect(HealthPermissionPolicy.missingRequired(granted), isEmpty);

      // 첫 요청 때 함께 요청할 선택 권한은 남아 있다.
      expect(HealthPermissionPolicy.missingRequestable(granted), {
        HealthPermissionPolicy.readHeartRate,
        HealthPermissionPolicy.readSpeed,
        HealthPermissionPolicy.readDistance,
      });
    });

    test('핵심 권한이 없으면 권한 요청이 필요하다', () {
      expect(HealthPermissionPolicy.needsRequest(const <String>{}), isTrue);
      expect(
        HealthPermissionPolicy.missingRequired(const <String>{}),
        {HealthPermissionPolicy.readExercise},
      );
      expect(
        HealthPermissionPolicy.missingRequestable(const <String>{}),
        HealthPermissionPolicy.requestable,
      );
    });

    test('READ_EXERCISE_ROUTES · READ_HEALTH_DATA_IN_BACKGROUND 는 필수 집합에서 제외한다', () {
      expect(
        HealthPermissionPolicy.required
            .contains(HealthPermissionPolicy.readExerciseRoutes),
        isFalse,
      );
      expect(
        HealthPermissionPolicy.required
            .contains(HealthPermissionPolicy.readHealthDataInBackground),
        isFalse,
      );
      // 일반 권한 요청 화면으로는 요청하지 않는다.
      expect(
        HealthPermissionPolicy.requestable
            .contains(HealthPermissionPolicy.readExerciseRoutes),
        isFalse,
      );
      expect(
        HealthPermissionPolicy.requestable
            .contains(HealthPermissionPolicy.readHealthDataInBackground),
        isFalse,
      );
      expect(
        HealthPermissionPolicy.consentOnly,
        {
          HealthPermissionPolicy.readExerciseRoutes,
          HealthPermissionPolicy.readHealthDataInBackground,
        },
      );

      // 운동 경로 권한이 getGrantedPermissions() 에 없어도 핵심 권한이 있으면 반복 요청하지 않는다.
      final granted = <String>{
        HealthPermissionPolicy.readExercise,
        HealthPermissionPolicy.readHeartRate,
        HealthPermissionPolicy.readSpeed,
        HealthPermissionPolicy.readDistance,
      };
      expect(HealthPermissionPolicy.hasRequired(granted), isTrue);
      expect(HealthPermissionPolicy.needsRequest(granted), isFalse);
    });

    test('권한 문자열은 Android Health Connect 권한 이름과 일치한다', () {
      expect(
        HealthPermissionPolicy.requestable,
        {
          'android.permission.health.READ_EXERCISE',
          'android.permission.health.READ_HEART_RATE',
          'android.permission.health.READ_SPEED',
          'android.permission.health.READ_DISTANCE',
        },
      );
      expect(
        HealthPermissionPolicy.readExerciseRoutes,
        'android.permission.health.READ_EXERCISE_ROUTES',
      );
    });

    test('HealthPermissionStatus 는 네이티브 응답을 해석한다', () {
      final status = HealthPermissionStatus.fromPlatform({
        'granted': [
          HealthPermissionPolicy.readExercise,
          HealthPermissionPolicy.readHeartRate,
          HealthPermissionPolicy.readSpeed,
          HealthPermissionPolicy.readDistance,
        ],
      });
      expect(status.hasRequired, isTrue);
      expect(status.needsRequest, isFalse);
      expect(status.missingRequestable, isEmpty);

      final partial = HealthPermissionStatus.fromPlatform({
        'granted': [HealthPermissionPolicy.readExercise],
      });
      expect(partial.hasRequired, isTrue);
      expect(partial.needsRequest, isFalse);
      expect(partial.missingRequestable.length, 3);

      final none =
          HealthPermissionStatus.fromPlatform({'granted': <String>[]});
      expect(none.needsRequest, isTrue);

      // 알 수 없는 응답은 권한 요청이 필요한 것으로 본다.
      expect(HealthPermissionStatus.fromPlatform(null).needsRequest, isTrue);
      expect(HealthPermissionStatus.fromPlatform('oops').needsRequest, isTrue);
    });
  });

  group('HealthConnectService.checkPermissions', () {
    test('네이티브 checkPermissions 결과를 그대로 돌려준다', () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'checkPermissions') {
          return {
            'granted': [HealthPermissionPolicy.readExercise],
            'missingRequired': <String>[],
            'missingRequestable': [
              HealthPermissionPolicy.readHeartRate,
              HealthPermissionPolicy.readSpeed,
              HealthPermissionPolicy.readDistance,
            ],
          };
        }
        return null;
      });

      final service = HealthConnectService();
      final status = await service.checkPermissions();
      expect(calls, ['checkPermissions']);
      expect(status.hasRequired, isTrue);
      expect(status.needsRequest, isFalse);
    });

    test('플랫폼 오류나 채널이 없으면 요청이 필요한 상태로 본다', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'HEALTH_CONNECT_ERROR', message: '실패');
      });
      final service = HealthConnectService();
      final failed = await service.checkPermissions();
      expect(failed.needsRequest, isTrue);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      final missing = await service.checkPermissions();
      expect(missing.needsRequest, isTrue);
    });
  });
}
