/// 시작 화면에 보여 줄 GPS 수신 상태 모델.
///
/// `geolocator` 없이도 테스트할 수 있도록 순수 Dart 로 둔다.
library;

/// GPS 신호 품질.
enum GpsFixQuality {
  /// 아직 위치를 받지 못함.
  searching,

  /// 정확도가 좋음 (25m 이하).
  good,

  /// 위치는 받았지만 정확도가 낮음 (25m 초과).
  weak,
}

/// 시작 화면 · 시작 버튼이 참고하는 GPS 상태.
class GpsStatus {
  /// 기기의 위치 서비스(GPS)가 켜져 있는지.
  final bool serviceEnabled;

  /// 위치 권한이 허용됐는지.
  final bool permissionGranted;

  /// 위치 권한이 영구 거부됐는지 (앱 설정에서 직접 켜야 함).
  final bool permissionDeniedForever;

  /// 최근 측정 정확도(m). 아직 수신 전이면 null.
  final double? accuracyMeters;

  /// 권한·서비스 상태를 확인 중인지.
  final bool checking;

  const GpsStatus({
    this.serviceEnabled = false,
    this.permissionGranted = false,
    this.permissionDeniedForever = false,
    this.accuracyMeters,
    this.checking = false,
  });

  /// 이 정확도 이하면 '좋음'으로 본다. (`LiveRunTracker.maxAccuracyMeters` 와 같은 기준)
  static const double goodAccuracyMeters = 25.0;

  /// 유효한 위치 측정값이 있는지.
  bool get hasFix =>
      accuracyMeters != null &&
      accuracyMeters!.isFinite &&
      accuracyMeters! >= 0;

  /// 위치 권한과 위치 서비스가 모두 준비됐는지.
  bool get ready => serviceEnabled && permissionGranted;

  GpsFixQuality get quality {
    if (!hasFix) return GpsFixQuality.searching;
    return accuracyMeters! <= goodAccuracyMeters
        ? GpsFixQuality.good
        : GpsFixQuality.weak;
  }

  /// 화면에 보여 줄 한 줄 상태 문구.
  String get label {
    if (checking) return 'GPS 상태 확인 중...';
    if (!serviceEnabled) return '위치 서비스가 꺼져 있어요';
    if (!permissionGranted) {
      return permissionDeniedForever ? '위치 권한이 꺼져 있어요 (앱 설정)' : '위치 권한이 필요해요';
    }
    if (!hasFix) return 'GPS 수신 중...';
    final rounded = accuracyMeters!.round();
    if (quality == GpsFixQuality.good) {
      return 'GPS 연결됨 (정확도 ${rounded}m)';
    }
    return 'GPS 연결됨 · 정확도 ${rounded}m (신호 약함)';
  }

  /// 상태 카드를 탭했을 때 무엇을 할 수 있는지 알려 주는 보조 문구.
  String? get actionHint {
    if (checking) return null;
    if (!serviceEnabled) return '탭하여 위치 설정 열기';
    if (!permissionGranted) {
      return permissionDeniedForever ? '탭하여 앱 설정 열기' : '탭하여 위치 권한 허용';
    }
    if (!hasFix) return '야외에서 GPS 신호를 받는 중이에요';
    return null;
  }

  GpsStatus copyWith({
    bool? serviceEnabled,
    bool? permissionGranted,
    bool? permissionDeniedForever,
    double? accuracyMeters,
    bool clearAccuracy = false,
    bool? checking,
  }) {
    return GpsStatus(
      serviceEnabled: serviceEnabled ?? this.serviceEnabled,
      permissionGranted: permissionGranted ?? this.permissionGranted,
      permissionDeniedForever:
          permissionDeniedForever ?? this.permissionDeniedForever,
      accuracyMeters:
          clearAccuracy ? null : (accuracyMeters ?? this.accuracyMeters),
      checking: checking ?? this.checking,
    );
  }

  /// 새 측정 정확도로 상태를 갱신한다. (권한·서비스가 준비되지 않았으면 무시)
  GpsStatus withAccuracy(double accuracy) {
    if (!ready) return this;
    if (!accuracy.isFinite || accuracy < 0) return this;
    return copyWith(accuracyMeters: accuracy);
  }

  @override
  bool operator ==(Object other) {
    return other is GpsStatus &&
        other.serviceEnabled == serviceEnabled &&
        other.permissionGranted == permissionGranted &&
        other.permissionDeniedForever == permissionDeniedForever &&
        other.accuracyMeters == accuracyMeters &&
        other.checking == checking;
  }

  @override
  int get hashCode => Object.hash(
        serviceEnabled,
        permissionGranted,
        permissionDeniedForever,
        accuracyMeters,
        checking,
      );
}
