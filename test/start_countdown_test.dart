import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/start_countdown.dart';

void main() {
  group('시작 카운트다운 순서', () {
    test('3 → 2 → 1 → 달리기를 시작합니다 순서로 진행된다', () {
      final countdown = StartCountdown();

      expect(countdown.index, 0);
      expect(countdown.isFinished, false);
      expect(countdown.current!.label, '3');
      expect(countdown.isGo, false);

      expect(countdown.advance(), false);
      expect(countdown.current!.label, '2');

      expect(countdown.advance(), false);
      expect(countdown.current!.label, '1');

      expect(countdown.advance(), false);
      expect(countdown.current!.label, '달리기를 시작합니다');
      expect(countdown.isGo, true);

      expect(countdown.advance(), true);
      expect(countdown.isFinished, true);
      expect(countdown.current, isNull);
    });

    test('음성 안내 문장은 화면 문구와 같고, 단계마다 1초 이상 머문다', () {
      for (final step in StartCountdown.steps) {
        expect(step.speech, step.label);
        expect(step.duration.inMilliseconds, greaterThanOrEqualTo(1000));
      }
      expect(StartCountdown.steps.where((s) => s.isGo).length, 1);
      expect(StartCountdown.steps.last.isGo, true);
      expect(
        StartCountdown.totalDuration,
        const Duration(milliseconds: 4300),
      );
    });

    test('남은 숫자 단계 수는 3 → 2 → 1 → 0 으로 줄어든다', () {
      final countdown = StartCountdown();
      expect(countdown.remainingNumberSteps, 3);
      countdown.advance();
      expect(countdown.remainingNumberSteps, 2);
      countdown.advance();
      expect(countdown.remainingNumberSteps, 1);
      countdown.advance();
      expect(countdown.remainingNumberSteps, 0);
      expect(countdown.isGo, true);
    });

    test('다음 단계를 미리 볼 수 있고 마지막 다음은 null 이다', () {
      final countdown = StartCountdown();
      expect(countdown.next!.label, '2');
      countdown.advance();
      countdown.advance();
      expect(countdown.current!.label, '1');
      expect(countdown.next!.label, '달리기를 시작합니다');
      countdown.advance();
      expect(countdown.next, isNull);
    });

    test('끝난 뒤 advance 를 더 불러도 true 로 유지되고, reset 하면 처음부터 다시 센다', () {
      final countdown = StartCountdown();
      while (!countdown.advance()) {}
      expect(countdown.isFinished, true);
      expect(countdown.advance(), true);
      expect(countdown.isFinished, true);

      countdown.reset();
      expect(countdown.index, 0);
      expect(countdown.current!.label, '3');
      expect(countdown.isFinished, false);
    });
  });
}
