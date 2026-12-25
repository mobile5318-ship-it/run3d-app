import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/widgets/live_run_header.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
    home: Scaffold(body: SafeArea(child: child)),
  );
}

void main() {
  group('실시간 러닝 헤더 (v1.7.0)', () {
    testWidgets('상단 자동 일시정지 안내 멘트를 없애고 큰 ✕ 나가기 알약 버튼을 보여 준다', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var exits = 0;
      await tester.pumpWidget(
        _host(LiveRunHeader(running: true, onExit: () => exits++)),
      );

      expect(find.text('LIVE · 실시간 러닝'), findsOneWidget);
      // v1.5.0 상단 상태 멘트는 사라졌다.
      expect(find.textContaining('자동 일시정지'), findsNothing);
      expect(find.textContaining('움직이면 자동 재개'), findsNothing);
      expect(find.textContaining('기록 중'), findsNothing);

      // 크고 누르기 쉬운 알약형 '나가기' 버튼 (높이 40 이상, 글자 + 아이콘).
      expect(find.byKey(const ValueKey('live-exit-button')), findsOneWidget);
      expect(find.text('나가기'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      final size = tester.getSize(find.byKey(const ValueKey('live-exit-button')));
      expect(size.height, greaterThanOrEqualTo(40));
      expect(size.width, greaterThanOrEqualTo(80));

      await tester.tap(find.byKey(const ValueKey('live-exit-button')));
      await tester.pump();
      expect(exits, 1);
    });

    testWidgets('비활성이면 나가기 버튼을 눌러도 콜백을 부르지 않는다', (tester) async {
      await tester.pumpWidget(
        _host(const LiveRunHeader(running: false, loading: true)),
      );
      expect(find.byKey(const ValueKey('live-exit-button')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('live-exit-button')));
      await tester.pump();
      expect(find.text('나가기'), findsOneWidget);
    });
  });
}
