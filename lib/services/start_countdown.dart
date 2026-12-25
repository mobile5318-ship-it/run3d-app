/// 러닝 시작 전 3 → 2 → 1 → "달리기를 시작합니다" 카운트다운 순서를 관리하는 순수 상태 머신.
///
/// 화면 전환·음성 안내·타이밍을 한 곳에서 정의해 단위 테스트로 검증한다.
library;

/// 카운트다운 한 단계.
class CountdownStep {
  /// 화면 중앙에 크게 보여 줄 문구. (`3`, `2`, `1`, `달리기를 시작합니다`)
  final String label;

  /// TTS 로 읽을 문장.
  final String speech;

  /// 이 단계가 화면에 머무는 시간.
  final Duration duration;

  /// 마지막 "달리기를 시작합니다" 단계인지.
  final bool isGo;

  const CountdownStep({
    required this.label,
    required this.speech,
    required this.duration,
    this.isGo = false,
  });

  @override
  bool operator ==(Object other) {
    return other is CountdownStep &&
        other.label == label &&
        other.speech == speech &&
        other.duration == duration &&
        other.isGo == isGo;
  }

  @override
  int get hashCode => Object.hash(label, speech, duration, isGo);
}

/// 시작 카운트다운 진행 상태.
class StartCountdown {
  /// 전체 단계 순서: 3(1초) → 2(1초) → 1(1초) → 달리기를 시작합니다(1.3초).
  static const List<CountdownStep> steps = <CountdownStep>[
    CountdownStep(
      label: '3',
      speech: '3',
      duration: Duration(seconds: 1),
    ),
    CountdownStep(
      label: '2',
      speech: '2',
      duration: Duration(seconds: 1),
    ),
    CountdownStep(
      label: '1',
      speech: '1',
      duration: Duration(seconds: 1),
    ),
    CountdownStep(
      label: '달리기를 시작합니다',
      speech: '달리기를 시작합니다',
      duration: Duration(milliseconds: 1300),
      isGo: true,
    ),
  ];

  int _index = 0;

  /// 현재 단계 위치(0부터).
  int get index => _index;

  /// 카운트다운이 끝났는지.
  bool get isFinished => _index >= steps.length;

  /// 현재 단계. 끝났으면 null.
  CountdownStep? get current => isFinished ? null : steps[_index];

  /// 다음 단계.
  CountdownStep? get next =>
      (_index + 1) >= steps.length ? null : steps[_index + 1];

  /// 지금이 "달리기를 시작합니다" 단계인지.
  bool get isGo => current?.isGo ?? false;

  /// 남은 숫자 단계 개수 (3, 2, 1 이면 3 → 2 → 1 → 0).
  int get remainingNumberSteps {
    var count = 0;
    for (var i = _index; i < steps.length; i++) {
      if (!steps[i].isGo) count++;
    }
    return count;
  }

  /// 카운트다운 전체 길이(4.3초).
  static Duration get totalDuration =>
      steps.fold(Duration.zero, (sum, step) => sum + step.duration);

  /// 다음 단계로 넘긴다. 마지막 단계를 지나 끝나면 true 를 돌려준다.
  bool advance() {
    if (isFinished) return true;
    _index++;
    return isFinished;
  }

  /// 처음(3)으로 되돌린다.
  void reset() => _index = 0;
}
