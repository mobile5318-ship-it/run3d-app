import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/services/run_history_repository.dart';

import 'helpers/test_runs.dart';

void main() {
  late Directory tempDir;
  late RunHistoryRepository repo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('run3d_history_test_');
    repo = RunHistoryRepository(directoryProvider: () async => tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('RunHistoryRepository (로컬 영구 저장)', () {
    test('기록을 저장하면 activity/run_history.json 에 쓰이고 새 저장소에서도 그대로 읽힌다', () async {
      final t1 = DateTime(2026, 12, 25, 15, 20);
      final data1 = makeRunData(start: t1, km: 2.0, seconds: 720);
      final saved1 = await repo.addRun(data1);

      // 가입 시 기본 제목이 붙는다.
      expect(saved1.title, '금요일 오후 러닝');
      expect(saved1.distanceKm, closeTo(2.0, 0.01));

      final file = File('${tempDir.path}/activity/run_history.json');
      expect(await file.exists(), isTrue);
      final decoded = jsonDecode(await file.readAsString()) as Map;
      expect((decoded['runs'] as List).length, 1);

      // 앱을 껐다 켠 것처럼 새 저장소로 읽는다.
      final reopened = RunHistoryRepository(directoryProvider: () async => tempDir);
      final records = await reopened.load();
      expect(records.length, 1);
      expect(records.first.id, saved1.id);
      expect(records.first.title, '금요일 오후 러닝');
      expect(records.first.points.length, saved1.points.length);
      expect(records.first.splits.length, saved1.splits.length);
      expect(reopened.isLoaded, isTrue);
    });

    test('최신 활동이 먼저 오도록 정렬된다', () async {
      final older = DateTime(2026, 12, 20, 8, 0);
      final newer = DateTime(2026, 12, 25, 7, 30);
      await repo.addRun(makeRunData(start: older, km: 3.0, seconds: 1000));
      await repo.addRun(makeRunData(start: newer, km: 1.0, seconds: 360));
      expect(repo.records.map((r) => r.activityTime).toList(), [newer, older]);
    });

    test('updateTitle 로 제목을 바꾸면 저장되고 다시 읽어도 유지된다', () async {
      final start = DateTime(2026, 12, 8, 5, 33);
      final saved = await repo.addRun(makeRunData(start: start, km: 1.0));
      expect(saved.title, '화요일 아침 러닝');

      final ok = await repo.updateTitle(saved.id, '화요일 새벽 한강 러닝');
      expect(ok, isTrue);
      expect(repo.records.first.title, '화요일 새벽 한강 러닝');

      final reopened = RunHistoryRepository(directoryProvider: () async => tempDir);
      await reopened.load();
      expect(reopened.records.first.title, '화요일 새벽 한강 러닝');

      expect(await repo.updateTitle('없는-id', 'x'), isFalse);
      expect(await repo.updateTitle(saved.id, '   '), isFalse);
    });

    test('같은 시작 시각의 기록을 두 번 저장하면 id 가 겹치지 않게 붙는다', () async {
      final start = DateTime(2026, 12, 25, 7, 0);
      final a = await repo.addRun(makeRunData(start: start, km: 1.0));
      final b = await repo.addRun(makeRunData(start: start, km: 2.0));
      expect(a.id, isNot(b.id));
      expect(b.id, startsWith(a.id));
      expect(repo.records.length, 2);
    });

    test('기록 삭제 · 파일이 깨졌을 때 빈 목록으로 복구', () async {
      final start = DateTime(2026, 12, 25, 7, 0);
      final a = await repo.addRun(makeRunData(start: start, km: 1.0));
      expect(await repo.remove(a.id), isTrue);
      expect(repo.records, isEmpty);

      final file = File('${tempDir.path}/activity/run_history.json');
      await file.writeAsString('{broken json');
      final reopened = RunHistoryRepository(directoryProvider: () async => tempDir);
      expect(await reopened.load(), isEmpty);
    });
  });
}
