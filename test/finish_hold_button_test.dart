import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/widgets/finish_hold_button.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
    home: Scaffold(body: Center(child: SizedBox(width: 180, child: child))),
  );
}

void main() {
  group('완주·저장 3초 롱프레스 버튼 (v1.7.0)', () {
    testWidgets('3초를 채우기 전에 손을 떼면 완료되지 않고 진행 링이 초기화된다', (tester) async {
      var completed = 0;
      await tester.pumpWidget(
        _host(FinishHoldButton(onCompleted: () => completed++)),
      );
      expect(find.text('완주·저장'), findsOneWidget);

      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(FinishHoldButton)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));

      // 누르는 동안 진행 링이 차오르고 문구가 바뀐다.
      expect(completed, 0);
      expect(find.byKey(const ValueKey('finish-hold-progress')), findsOneWidget);
      final half = tester.widget<CircularProgressIndicator>(
        find.byKey(const ValueKey('finish-hold-progress')),
      );
      expect(half.value, closeTo(0.5, 0.05));
      expect(find.text('계속 누르세요'), findsOneWidget);

      // 2.5초에서 손을 떼면 취소.
      await tester.pump(const Duration(milliseconds: 1000));
      await gesture.up();
      await tester.pump();

      expect(completed, 0);
      expect(find.byKey(const ValueKey('finish-hold-progress')), findsNothing);
      expect(find.text('완주·저장'), findsOneWidget);

      // 다시 짧게 눌러도 완료되지 않는다.
      await tester.tap(find.byKey(const ValueKey('finish-hold-button')));
      await tester.pump(const Duration(seconds: 1));
      expect(completed, 0);

      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('3초 이상 누르고 있으면 완료 콜백이 한 번 호출된다', (tester) async {
      var completed = 0;
      await tester.pumpWidget(
        _host(FinishHoldButton(onCompleted: () => completed++)),
      );

      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(FinishHoldButton)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2900));
      expect(completed, 0);

      await tester.pump(const Duration(milliseconds: 200));
      expect(completed, 1);

      // 계속 누르고 있어도 한 번만 호출된다.
      await tester.pump(const Duration(seconds: 2));
      expect(completed, 1);
      await gesture.up();
      await tester.pump();
      expect(find.text('완주·저장'), findsOneWidget);
    });

    testWidgets('비활성 상태에서는 길게 눌러도 완료되지 않는다', (tester) async {
      var completed = 0;
      await tester.pumpWidget(
        _host(
          FinishHoldButton(enabled: false, onCompleted: () => completed++),
        ),
      );
      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(FinishHoldButton)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(completed, 0);
      await gesture.up();
      await tester.pump();
    });
  });
}
