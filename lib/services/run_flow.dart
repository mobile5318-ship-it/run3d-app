/// Run3D 화면 흐름 상태 머신.
///
/// `시작 화면 → 카운트다운 → 달리기 → 일시정지 → 기록 재생` 순서를 한 곳에서
/// 관리해 버튼·타이머·뒤로가기가 꼬이지 않게 하고 단위 테스트로 검증한다.
library;

/// 현재 화면 단계.
enum RunStage {
  /// 나이키 런 스타일 시작 화면 (목표 거리·시간 설정 · GPS 상태 · START).
  setup,

  /// START 를 누른 뒤 3 → 2 → 1 → "달리기를 시작합니다" 카운트다운.
  countdown,

  /// 3D 지도 실시간 러닝 화면 · 기록 중.
  running,

  /// 실시간 러닝 일시정지.
  paused,

  /// GPX · 헬스 커넥트 기록 3D 재생 화면.
  replay,
}

/// 화면 전환 규칙을 담은 순수 상태 머신.
class RunFlow {
  RunStage _stage = RunStage.setup;

  RunStage get stage => _stage;

  bool get isSetup => _stage == RunStage.setup;
  bool get isCountdown => _stage == RunStage.countdown;
  bool get isRunning => _stage == RunStage.running;
  bool get isPaused => _stage == RunStage.paused;
  bool get isReplay => _stage == RunStage.replay;

  /// 카운트다운 · 달리기 · 일시정지 중인지 (실시간 러닝 화면).
  bool get isLive =>
      _stage == RunStage.countdown ||
      _stage == RunStage.running ||
      _stage == RunStage.paused;

  /// 시작 화면에서 카운트다운을 시작한다.
  bool beginCountdown() => _move(RunStage.setup, RunStage.countdown);

  /// 카운트다운을 취소하고 시작 화면으로 돌아간다.
  bool cancelCountdown() => _move(RunStage.countdown, RunStage.setup);

  /// 카운트다운이 끝나 실제 기록(달리기)을 시작한다.
  bool beginRun() => _move(RunStage.countdown, RunStage.running);

  /// 달리기를 일시정지한다.
  bool pause() => _move(RunStage.running, RunStage.paused);

  /// 일시정지한 달리기를 다시 시작한다.
  bool resume() => _move(RunStage.paused, RunStage.running);

  /// 완주·저장을 마치고 방금 기록을 3D 재생 화면으로 연다.
  bool finishToReplay() {
    if (_stage != RunStage.running && _stage != RunStage.paused) return false;
    _stage = RunStage.replay;
    return true;
  }

  /// 카운트다운 · 달리기 · 일시정지를 중단하고 시작 화면으로 돌아간다.
  bool exitLive() {
    if (!isLive) return false;
    _stage = RunStage.setup;
    return true;
  }

  /// 시작 화면에서 기록 재생 화면을 연다.
  bool openReplay() => _move(RunStage.setup, RunStage.replay);

  /// 기록 재생 화면을 닫고 시작 화면으로 돌아간다.
  bool closeReplay() => _move(RunStage.replay, RunStage.setup);

  /// 항상 시작 화면으로 되돌린다.
  void reset() => _stage = RunStage.setup;

  bool _move(RunStage from, RunStage to) {
    if (_stage != from) return false;
    _stage = to;
    return true;
  }
}
