/// 헬스 커넥트 권한 판별 규칙 (순수 Dart, 단위 테스트용).
///
/// Android `HealthConnectRepository.kt` 의 권한 집합과 같은 문자열을 쓴다.
/// - [required]: 운동 세션 목록을 읽는 데 반드시 필요한 핵심 권한.
/// - [optional]: 있으면 거리 · 심박 · 속도까지 보여 주는 선택 권한.
///   처음 한 번만 함께 요청하고, 한 번 허용하면 다시 묻지 않는다.
/// - [consentOnly]: 일반 권한 요청 화면으로는 허용할 수 없고
///   세션별 동의 대화상자(`ExerciseRouteRequestContract`)나 기기 설정에서만 허용되는 권한.
///   `READ_EXERCISE_ROUTES` 나 `READ_HEALTH_DATA_IN_BACKGROUND` 를 필수 권한으로 비교하면
///   `getGrantedPermissions()` 에 절대 나타나지 않아 매번 `false` 가 되어 권한을 다시 묻게 된다.
library;

class HealthPermissionPolicy {
  HealthPermissionPolicy._();

  static const String readExercise = 'android.permission.health.READ_EXERCISE';
  static const String readHeartRate =
      'android.permission.health.READ_HEART_RATE';
  static const String readSpeed = 'android.permission.health.READ_SPEED';
  static const String readDistance = 'android.permission.health.READ_DISTANCE';

  /// 운동 경로: 일반 권한 요청으로는 허용되지 않고 세션별 동의/기기 설정에서만 허용된다.
  static const String readExerciseRoutes =
      'android.permission.health.READ_EXERCISE_ROUTES';

  /// 백그라운드 읽기: 이 앱은 화면이 켜진 상태에서만 읽으므로 요청하지 않는다.
  static const String readHealthDataInBackground =
      'android.permission.health.READ_HEALTH_DATA_IN_BACKGROUND';

  /// 세션 목록 조회에 반드시 필요한 핵심 권한.
  static const Set<String> required = <String>{readExercise};

  /// 있으면 거리 · 심박 · 속도까지 보여 주는 선택 권한.
  static const Set<String> optional = <String>{
    readHeartRate,
    readSpeed,
    readDistance,
  };

  /// 일반 권한 요청 화면(PermissionController)으로 요청할 수 있는 권한 전체.
  static const Set<String> requestable = <String>{...required, ...optional};

  /// 일반 권한 요청으로는 허용할 수 없는 권한. 필수 판정에서 제외한다.
  static const Set<String> consentOnly = <String>{
    readExerciseRoutes,
    readHealthDataInBackground,
  };

  /// 핵심 권한이 모두 허용되었는지.
  static bool hasRequired(Iterable<String> granted) {
    final set = granted.toSet();
    return required.every(set.contains);
  }

  /// 권한을 다시 요청해야 하는지. 핵심 권한이 이미 있으면 선택 권한이 빠져 있어도 묻지 않는다.
  static bool needsRequest(Iterable<String> granted) => !hasRequired(granted);

  /// 아직 허용되지 않은 핵심 권한.
  static Set<String> missingRequired(Iterable<String> granted) {
    final set = granted.toSet();
    return required.where((p) => !set.contains(p)).toSet();
  }

  /// 아직 허용되지 않은 요청 가능 권한(핵심 + 선택). 첫 요청 때 함께 요청한다.
  static Set<String> missingRequestable(Iterable<String> granted) {
    final set = granted.toSet();
    return requestable.where((p) => !set.contains(p)).toSet();
  }
}
