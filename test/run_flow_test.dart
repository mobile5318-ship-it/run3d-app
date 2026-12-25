import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/run_flow.dart';

void main() {
  group('화면 흐름 상태 머신', () {
    test('기본은 시작 화면(setup)이다', () {
      final flow = RunFlow();
      expect(flow.stage, RunStage.setup);
      expect(flow.isSetup, true);
      expect(flow.isLive, false);
      expect(flow.isReplay, false);
    });

    test('시작 화면 → 카운트다운 → 달리기 → 일시정지 → 재개 → 완주(재생) 흐름', () {
      final flow = RunFlow();

      expect(flow.beginCountdown(), true);
      expect(flow.stage, RunStage.countdown);
      expect(flow.isLive, true);

      expect(flow.beginRun(), true);
      expect(flow.stage, RunStage.running);
      expect(flow.isRunning, true);

      expect(flow.pause(), true);
      expect(flow.stage, RunStage.paused);
      expect(flow.isPaused, true);

      expect(flow.resume(), true);
      expect(flow.stage, RunStage.running);

      expect(flow.finishToReplay(), true);
      expect(flow.stage, RunStage.replay);
      expect(flow.isLive, false);

      expect(flow.closeReplay(), true);
      expect(flow.stage, RunStage.setup);
    });

    test('일시정지 상태에서도 완주·저장 → 재생 화면으로 갈 수 있다', () {
      final flow = RunFlow();
      flow.beginCountdown();
      flow.beginRun();
      flow.pause();
      expect(flow.finishToReplay(), true);
      expect(flow.isReplay, true);
    });

    test('순서에 맞지 않는 전환은 거부하고 상태를 바꾸지 않는다', () {
      final flow = RunFlow();

      expect(flow.beginRun(), false); // 시작 화면에서 바로 달리기 불가
      expect(flow.pause(), false);
      expect(flow.resume(), false);
      expect(flow.finishToReplay(), false);
      expect(flow.exitLive(), false);
      expect(flow.closeReplay(), false);
      expect(flow.stage, RunStage.setup);

      flow.beginCountdown();
      expect(flow.beginCountdown(), false);
      expect(flow.pause(), false);
      expect(flow.finishToReplay(), false);
      expect(flow.openReplay(), false);
      expect(flow.stage, RunStage.countdown);

      flow.beginRun();
      expect(flow.beginCountdown(), false);
      expect(flow.beginRun(), false);
      expect(flow.resume(), false);
      expect(flow.openReplay(), false);
      expect(flow.stage, RunStage.running);
    });

    test('카운트다운 취소 · 달리기 중단은 시작 화면으로 돌아간다', () {
      final flow = RunFlow();
      flow.beginCountdown();
      expect(flow.cancelCountdown(), true);
      expect(flow.stage, RunStage.setup);

      flow.beginCountdown();
      flow.beginRun();
      expect(flow.exitLive(), true);
      expect(flow.stage, RunStage.setup);

      flow.beginCountdown();
      flow.beginRun();
      flow.pause();
      expect(flow.exitLive(), true);
      expect(flow.stage, RunStage.setup);
    });

    test('시작 화면에서 GPX · 헬스 커넥트 재생 화면을 열고 닫는다', () {
      final flow = RunFlow();
      expect(flow.openReplay(), true);
      expect(flow.isReplay, true);
      expect(flow.isLive, false);
      expect(flow.closeReplay(), true);
      expect(flow.isSetup, true);
    });

    test('reset 은 어떤 상태에서도 시작 화면으로 되돌린다', () {
      final flow = RunFlow();
      flow.beginCountdown();
      flow.beginRun();
      flow.reset();
      expect(flow.stage, RunStage.setup);
      expect(flow.isLive, false);
    });
  });
}
