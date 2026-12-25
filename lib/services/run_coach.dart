/// 실시간 러닝 목표(거리·시간)와 1km 구간 음성 코칭 멘트 계산.
///
/// 네트워크·플랫폼 의존성이 없는 순수 Dart 로직이라 단위 테스트로 검증한다.
library;

/// 목표 거리(km)와 목표 시간(분) 설정. 기본값은 5.0km / 30분.
class RunGoal {
  final double targetKm;
  final double targetMinutes;

  const RunGoal({this.targetKm = 5.0, this.targetMinutes = 30.0});

  static const double minKm = 1.0;
  static const double maxKm = 100.0;
  static const double kmStep = 0.5;
  static const double minMinutes = 5.0;
  static const double maxMinutes = 600.0;
  static const double minuteStep = 1.0;

  /// 목표 시간(초).
  double get targetSeconds => targetMinutes * 60.0;

  /// 목표 거리를 목표 시간에 완주하기 위한 기준 페이스(초/km).
  double get targetPaceSecondsPerKm => targetSeconds / targetKm;

  RunGoal copyWith({double? targetKm, double? targetMinutes}) {
    return RunGoal(
      targetKm: targetKm ?? this.targetKm,
      targetMinutes: targetMinutes ?? this.targetMinutes,
    );
  }

  /// 거리 목표를 [kmStep] 단위로 조정하고 범위 안으로 제한한다.
  RunGoal adjustedKm(double delta) {
    final next = ((targetKm + delta) / kmStep).round() * kmStep;
    return copyWith(targetKm: next.clamp(minKm, maxKm).toDouble());
  }

  /// 시간 목표를 [minuteStep] 단위로 조정하고 범위 안으로 제한한다.
  RunGoal adjustedMinutes(double delta) {
    final next = (targetMinutes + delta).roundToDouble();
    return copyWith(
        targetMinutes: next.clamp(minMinutes, maxMinutes).toDouble());
  }

  /// 화면 표시용 거리 라벨. 예: `5.0 km`, `5.5 km`
  String get kmLabel => '${targetKm.toStringAsFixed(1)} km';

  /// 화면 표시용 시간 라벨. 예: `30분`
  String get minutesLabel {
    if (targetMinutes == targetMinutes.roundToDouble()) {
      return '${targetMinutes.round()}분';
    }
    return '${targetMinutes.toStringAsFixed(1)}분';
  }

  @override
  bool operator ==(Object other) {
    return other is RunGoal &&
        other.targetKm == targetKm &&
        other.targetMinutes == targetMinutes;
  }

  @override
  int get hashCode => Object.hash(targetKm, targetMinutes);
}

/// 1km 통과 안내의 분기 상태.
enum KmCoachStatus {
  /// 목표 코칭이 꺼져 있어 구간 페이스만 안내.
  splitOnly,

  /// 남은 거리 · 남은 시간으로 필요 페이스를 안내.
  onTrack,

  /// 남은 시간이 너무 촉박해 필요 페이스가 비현실적.
  tooTight,

  /// 남은 시간이 넉넉해 아무 페이스나 가능.
  tooLoose,

  /// 목표 거리를 완주함.
  goalReached,

  /// 목표 시간을 이미 초과함.
  overtime,
}

/// 1km 지점에서 계산한 코칭 결과.
class KmCoachResult {
  final int km;

  /// 이번 1km 구간 시간(초).
  final double splitSeconds;

  /// 1km 지점 통과 시점의 누적 경과 시간(초).
  final double elapsedSeconds;

  /// 1km 지점 통과 시점의 누적 거리(km).
  final double totalKm;

  /// 목표까지 남은 거리(km). 목표 코칭이 꺼져 있으면 null.
  final double? remainingKm;

  /// 목표까지 남은 시간(초). 목표 코칭이 꺼져 있으면 null.
  final double? remainingSeconds;

  /// 남은 거리를 남은 시간 안에 완주하기 위한 필요 페이스(초/km). 계산할 수 없으면 null.
  final double? requiredPaceSecondsPerKm;

  final KmCoachStatus status;

  /// 음성으로 읽을 한국어 멘트.
  final String speech;

  const KmCoachResult({
    required this.km,
    required this.splitSeconds,
    required this.elapsedSeconds,
    required this.totalKm,
    required this.status,
    required this.speech,
    this.remainingKm,
    this.remainingSeconds,
    this.requiredPaceSecondsPerKm,
  });
}

/// 목표 거리·시간을 바탕으로 음성 코칭 멘트를 만든다.
class RunCoach {
  RunCoach._();

  /// 일시정지(수동·자동) 시 음성 안내 (v1.7.0).
  static const String pauseSpeech = '운동을 일시정지합니다';

  /// 재개(수동·자동) 시 음성 안내 (v1.7.0).
  static const String resumeSpeech = '운동을 다시 시작합니다';

  /// 이보다 빠른 필요 페이스(초/km)는 현실적이지 않다고 보고 독려 멘트로 바꾼다. (2분 30초/km)
  static const double minReasonablePace = 150.0;

  /// 이보다 느린 필요 페이스(초/km)는 시간이 넉넉하다고 본다. (20분/km)
  static const double maxUsefulPace = 1200.0;

  /// 1km 지점을 지날 때의 멘트를 계산한다.
  ///
  /// [goal]이 null이면 목표 코칭 없이 이번 구간 페이스만 안내한다.
  /// 목표 달성·시간 초과·촉박·여유 등 분기마다 자연스러운 멘트로 바꾼다.
  static KmCoachResult buildKmFeedback({
    required int km,
    required double splitSeconds,
    required double elapsedSeconds,
    required double totalDistanceMeters,
    RunGoal? goal,
    double completeToleranceMeters = 25.0,
  }) {
    final validSplit =
        splitSeconds.isFinite && splitSeconds > 0 ? splitSeconds : null;
    final totalKm = totalDistanceMeters / 1000.0;

    // 자유 러닝(목표 없음): 목표 대비 필요 페이스 없이 이번 구간 페이스만 안내한다.
    if (goal == null) {
      final splitSentence = validSplit == null
          ? '이번 구간 페이스는 계산할 수 없습니다.'
          : '이번 구간 페이스는 ${formatPaceSpeech(validSplit)}입니다.';
      return KmCoachResult(
        km: km,
        splitSeconds: splitSeconds,
        elapsedSeconds: elapsedSeconds,
        totalKm: totalKm,
        status: KmCoachStatus.splitOnly,
        speech: '$km킬로미터 통과, $splitSentence',
      );
    }

    final splitSentence = validSplit == null
        ? '현재 구간 페이스는 계산할 수 없습니다.'
        : '현재 구간 페이스는 ${formatPaceSpeech(validSplit)}입니다.';
    final head = '$km킬로미터 통과. $splitSentence';

    final remainingKm = _nonNegative(goal.targetKm - totalKm);
    final remainingSeconds = goal.targetSeconds - elapsedSeconds;

    // 1) 목표 거리 완주 (GPS 오차를 고려해 25m 이내면 완주로 본다).
    if (totalDistanceMeters >=
        goal.targetKm * 1000.0 - completeToleranceMeters) {
      final diff = goal.targetSeconds - elapsedSeconds;
      final goalKm = formatKmSpeech(goal.targetKm);
      final goalTime = formatDurationSpeech(goal.targetSeconds);
      final String tail;
      if (diff >= 1.0) {
        tail =
            '목표 시간 $goalTime보다 ${formatDurationSpeech(diff)} 빨리 완주했어요. 수고하셨어요!';
      } else if (diff <= -1.0) {
        tail =
            '목표 시간 $goalTime은 ${formatDurationSpeech(-diff)} 넘겼지만, 끝까지 완주했어요. 수고하셨어요!';
      } else {
        tail = '목표 시간 $goalTime에 딱 맞춰 완주했어요. 수고하셨어요!';
      }
      return KmCoachResult(
        km: km,
        splitSeconds: splitSeconds,
        elapsedSeconds: elapsedSeconds,
        totalKm: totalKm,
        remainingKm: remainingKm,
        remainingSeconds: remainingSeconds,
        status: KmCoachStatus.goalReached,
        speech: '$head 목표 거리 $goalKm를 완주했어요. $tail',
      );
    }

    // 2) 이미 목표 시간을 초과한 경우: 오류 없이 격려 멘트.
    if (remainingSeconds <= 0) {
      final overText = formatDurationSpeech(-remainingSeconds);
      final goalTime = formatDurationSpeech(goal.targetSeconds);
      return KmCoachResult(
        km: km,
        splitSeconds: splitSeconds,
        elapsedSeconds: elapsedSeconds,
        totalKm: totalKm,
        remainingKm: remainingKm,
        remainingSeconds: remainingSeconds,
        status: KmCoachStatus.overtime,
        speech: '$head 목표 시간 $goalTime을 $overText 넘겼어요. '
            '남은 거리 ${formatKmSpeech(remainingKm)}는 서두르지 말고 편한 페이스로 끝까지 이어가세요. 힘내세요!',
      );
    }

    // 3) 남은 시간 / 남은 거리 = 앞으로 필요한 페이스(초/km).
    final requiredPace = remainingSeconds / remainingKm;
    final requiredText = formatPaceSpeech(requiredPace);

    if (requiredPace < minReasonablePace) {
      return KmCoachResult(
        km: km,
        splitSeconds: splitSeconds,
        elapsedSeconds: elapsedSeconds,
        totalKm: totalKm,
        remainingKm: remainingKm,
        remainingSeconds: remainingSeconds,
        requiredPaceSecondsPerKm: requiredPace,
        status: KmCoachStatus.tooTight,
        speech: '$head 목표 시간 안에 들어오기에는 남은 시간이 촉박해요. '
            '무리하지 말고 할 수 있는 만큼 힘내 보세요!',
      );
    }

    if (requiredPace > maxUsefulPace) {
      return KmCoachResult(
        km: km,
        splitSeconds: splitSeconds,
        elapsedSeconds: elapsedSeconds,
        totalKm: totalKm,
        remainingKm: remainingKm,
        remainingSeconds: remainingSeconds,
        requiredPaceSecondsPerKm: requiredPace,
        status: KmCoachStatus.tooLoose,
        speech:
            '$head 남은 시간이 넉넉해요. 남은 거리 ${formatKmSpeech(remainingKm)}는 편한 페이스로 이어가세요.',
      );
    }

    return KmCoachResult(
      km: km,
      splitSeconds: splitSeconds,
      elapsedSeconds: elapsedSeconds,
      totalKm: totalKm,
      remainingKm: remainingKm,
      remainingSeconds: remainingSeconds,
      requiredPaceSecondsPerKm: requiredPace,
      status: KmCoachStatus.onTrack,
      speech: '$head 목표 시간 안에 완주하려면 남은 거리 ${formatKmSpeech(remainingKm)}를 '
          '킬로미터당 $requiredText 페이스로 이어가세요.',
    );
  }

  /// 달리기 시작 멘트.
  static String buildStartMessage({RunGoal? goal}) {
    if (goal == null) {
      return '러닝을 시작합니다. 1킬로미터마다 이번 구간 페이스를 알려드릴게요. 화이팅!';
    }
    return '러닝을 시작합니다. 오늘 목표는 ${formatKmSpeech(goal.targetKm)}를 '
        '${formatDurationSpeech(goal.targetSeconds)} 안에 완주하는 거예요. '
        '목표 페이스는 킬로미터당 ${formatPaceSpeech(goal.targetPaceSecondsPerKm)}입니다. 화이팅!';
  }

  /// 완주·저장 시 멘트.
  static String buildFinishMessage({
    required double totalDistanceMeters,
    required double elapsedSeconds,
    RunGoal? goal,
  }) {
    final km = (totalDistanceMeters / 1000.0 * 10).round() / 10.0;
    final distanceText = km <= 0 ? '0미터' : formatKmSpeech(km);
    final timeText = formatDurationSpeech(elapsedSeconds);
    final base = '러닝을 완료했습니다. 총 거리 $distanceText, 기록은 $timeText입니다.';
    if (goal != null && totalDistanceMeters >= goal.targetKm * 1000.0 - 25.0) {
      return '$base 목표 거리를 달성했어요. 정말 수고하셨어요!';
    }
    return '$base 수고하셨어요!';
  }

  /// 초/km 페이스를 "5분 30초"처럼 읽는 문장으로 바꾼다. (예: 360 → "6분")
  static String formatPaceSpeech(double secondsPerKm) {
    if (!secondsPerKm.isFinite || secondsPerKm <= 0) return '0초';
    return formatDurationSpeech(secondsPerKm);
  }

  /// 초를 "5분 30초" / "6분" / "45초" / "1시간 2분 5초"처럼 읽는 문장으로 바꾼다.
  static String formatDurationSpeech(double seconds) {
    if (!seconds.isFinite || seconds <= 0) return '0초';
    final s = seconds.round();
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    final parts = <String>[];
    if (h > 0) parts.add('$h시간');
    if (m > 0) parts.add('$m분');
    if (sec > 0 || parts.isEmpty) parts.add('$sec초');
    return parts.join(' ');
  }

  /// 거리를 "5킬로미터" / "4킬로미터 200미터" / "800미터"처럼 읽는 문장으로 바꾼다.
  /// 미터는 10m 단위로 반올림한다.
  static String formatKmSpeech(double km) {
    if (!km.isFinite || km <= 0) return '0미터';
    var whole = km.floor();
    var meters = (((km - whole) * 1000.0) / 10.0).round() * 10;
    if (meters >= 1000) {
      whole += 1;
      meters = 0;
    }
    if (whole == 0) return '$meters미터';
    if (meters == 0) return '$whole킬로미터';
    return '$whole킬로미터 $meters미터';
  }

  static double _nonNegative(double v) => v.isFinite && v > 0 ? v : 0.0;
}
