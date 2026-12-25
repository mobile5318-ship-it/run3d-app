import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/models/run_data.dart';
import 'package:run3d/models/run_record.dart';
import 'package:run3d/screens/activity_screen.dart';
import 'package:run3d/services/run_history_repository.dart';

import 'helpers/test_runs.dart';

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final now = DateTime(2026, 12, 25, 15, 0);
  late Directory tempDir;
  late RunHistoryRepository repo;
  late RunRecord r1;
  late RunRecord r2;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('run3d_activity_widget_');
    repo = RunHistoryRepository(
      directoryProvider: () async => tempDir,
      writer: (file, content) async {},
    );
    await repo.load();

    // 2026. 12. 8. 05:33 화요일 · 7.42km · 35:24 (1km 구간 7개)
    final data1 = makeRunData(
      start: DateTime(2026, 12, 8, 5, 33),
      km: 7.42,
      seconds: 2124,
    );
    r1 = await repo.addRun(data1);
    // 2026. 12. 20. 09:00 일요일 · 5.11km · 25:20
    final data2 = makeRunData(
      start: DateTime(2026, 12, 20, 9, 0),
      km: 5.11,
      seconds: 1520,
    );
    r2 = await repo.addRun(data2);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Widget wrap(Widget child) {
    return MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: child,
    );
  }

  group('활동 화면 (주/월/년/전체 · 막대 그래프 · 최근 활동)', () {
    testWidgets('월 기본 화면: 기간 탭 · 기간 선택 · 큰 총 거리 · 요약 지표 · 막대 그래프 · 최근 활동',
        (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        wrap(ActivityScreen(history: repo, now: () => now)),
      );
      await tester.pumpAndSettle();

      // 기간 탭 4개.
      expect(find.byKey(const ValueKey('activity-tab-week')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity-tab-month')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity-tab-year')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity-tab-all')), findsOneWidget);
      expect(find.text('주'), findsOneWidget);
      expect(find.text('월'), findsOneWidget);
      expect(find.text('년'), findsOneWidget);
      expect(find.text('전체'), findsOneWidget);

      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-period-label'))).data,
        '2026년 12월',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-total-distance'))).data,
        '12.53',
      );
      expect(find.text('킬로미터'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-summary-runs'))).data,
        '2',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-summary-pace'))).data,
        RunData.formatPaceQuoted(3644 / 12.53),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-summary-time'))).data,
        '1:00:44',
      );

      expect(find.byKey(const ValueKey('activity-bar-chart')), findsOneWidget);
      expect(find.text('최근 활동'), findsOneWidget);
      expect(find.byKey(ValueKey('activity-card-${r1.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('activity-card-${r2.id}')), findsOneWidget);
      expect(find.text('2026. 12. 8.'), findsOneWidget);
      expect(find.text('화요일 아침 러닝'), findsOneWidget);
      expect(find.textContaining('7.42 km'), findsOneWidget);
    });

    testWidgets('주/년/전체 전환과 이전 기간 이동이 집계를 바꾼다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        wrap(ActivityScreen(history: repo, now: () => now)),
      );
      await tester.pumpAndSettle();

      // 주: 이번 주(12/21~27)에는 기록이 없다.
      await tester.tap(find.byKey(const ValueKey('activity-tab-week')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-period-label'))).data,
        '2026년 12월 21일 – 27일',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-total-distance'))).data,
        '0.00',
      );
      expect(find.byKey(const ValueKey('activity-empty')), findsOneWidget);

      // 이전 주(12/14~20)에는 12/20 일요일 5.11km 기록이 있다.
      await tester.tap(find.byKey(const ValueKey('period-prev')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-period-label'))).data,
        '2026년 12월 14일 – 20일',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-total-distance'))).data,
        '5.11',
      );
      expect(find.byKey(ValueKey('activity-card-${r2.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('activity-card-${r1.id}')), findsNothing);

      // 년: 12개월 막대, 12.53km.
      await tester.tap(find.byKey(const ValueKey('activity-tab-year')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-period-label'))).data,
        '2026년',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-total-distance'))).data,
        '12.53',
      );

      // 전체.
      await tester.tap(find.byKey(const ValueKey('activity-tab-all')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-period-label'))).data,
        '전체 기간',
      );
      expect(find.byKey(const ValueKey('period-prev')), findsNothing);
      expect(find.byKey(const ValueKey('period-next')), findsNothing);
      expect(find.byKey(ValueKey('activity-card-${r1.id}')), findsOneWidget);
    });

    testWidgets('최근 활동 → 상세 기록: 지표 · 1km 구간 · 제목 수정 · 3D 지도 재생 결과 반환',
        (tester) async {
      _usePhoneSize(tester);
      RunRecord? replayed;

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const ValueKey('open-activity'),
                  onPressed: () async {
                    replayed = await Navigator.of(context).push<RunRecord>(
                      MaterialPageRoute(
                        builder: (_) => ActivityScreen(
                          history: repo,
                          now: () => now,
                        ),
                      ),
                    );
                  },
                  child: const Text('활동 열기'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-activity')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(ValueKey('activity-card-${r1.id}')));
      await tester.pumpAndSettle();

      // 상세 기록 화면.
      expect(find.text('활동 상세'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-datetime'))).data,
        '2026. 12. 8. - 05:33',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-title'))).data,
        '화요일 아침 러닝',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-distance'))).data,
        '7.42',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-pace'))).data,
        RunData.formatPaceQuoted(2124 / 7.42),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-duration'))).data,
        '35:24',
      );
      // 7.42km × 65kg × 1.036 = 499.7 → 500 kcal
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-calories'))).data,
        '${(7.42 * 65 * 1.036).round()}',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-elevation'))).data,
        '0 m',
      );

      // 제목 수정 (상단 영역).
      await tester.tap(find.byKey(const ValueKey('detail-title-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('detail-title-field')),
        '화요일 새벽 한강 러닝',
      );
      await tester.tap(find.byKey(const ValueKey('detail-title-save')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-title'))).data,
        '화요일 새벽 한강 러닝',
      );
      expect(repo.findById(r1.id)!.title, '화요일 새벽 한강 러닝');

      // 1km 구간 기록 (스크롤 영역).
      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('detail-replay-button')),
        200,
        scrollable: scrollable,
      );
      expect(find.text('3D 지도로 재생'), findsOneWidget);
      expect(repo.findById(r1.id)!.splits.length, 7);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('detail-split-1')),
        200,
        scrollable: scrollable,
      );
      expect(find.byKey(const ValueKey('detail-split-1')), findsOneWidget);
      expect(find.text('1km 구간 기록'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('detail-split-7')),
        300,
        scrollable: scrollable,
      );
      expect(find.byKey(const ValueKey('detail-split-7')), findsOneWidget);

      // 3D 지도로 재생 → 상세 pop → 활동 화면 pop → RunRecord 반환.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('detail-replay-button')),
        -300,
        scrollable: scrollable,
      );
      await tester.tap(find.byKey(const ValueKey('detail-replay-button')));
      await tester.pumpAndSettle();

      expect(replayed, isNotNull);
      expect(replayed!.id, r1.id);
      expect(replayed!.title, '화요일 새벽 한강 러닝');
      expect(find.byKey(const ValueKey('open-activity')), findsOneWidget);
    });
  });
}
