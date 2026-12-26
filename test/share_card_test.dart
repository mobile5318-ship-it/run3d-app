import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:run3d/screens/share_card_screen.dart';
import 'package:run3d/services/share_card_exporter.dart';
import 'package:run3d/services/share_card_summary.dart';
import 'package:run3d/widgets/share_card_preview.dart';

import 'helpers/test_runs.dart';

/// 1×1 투명 PNG.
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
    home: child,
  );
}

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final record = summaryRecord(
    id: '20261225063000',
    time: DateTime(2026, 12, 25, 6, 30),
    km: 5.0,
    seconds: 1500,
    title: '금요일 아침 러닝',
  );

  group('공유 카드 텍스트 요약 (v1.7.0)', () {
    test('역주행 없이 나이키 런 클럽 스타일 표기를 만든다', () {
      final s = ShareCardSummary.fromRecord(record);
      expect(s.kmText, '5.00');
      expect(s.kmUnit, 'KM');
      expect(s.paceText, "5'00\"");
      expect(s.durationText, '25:00');
      expect(s.dateText, '2026. 12. 25.');
      expect(s.title, '금요일 아침 러닝');
      expect(s.caloriesText, '${record.estimatedCalories} KCAL');
      expect(s.shareText(), contains('5.00 KM'));
      expect(s.shareText(), contains('25:00'));
      expect(s.shareText(), contains("5'00\"/km"));
    });

    test('거리가 짧아 페이스가 없으면 -- 로 표시한다', () {
      final short = summaryRecord(
        id: 'short',
        time: DateTime(2026, 12, 25, 6, 30),
        km: 0.02,
        seconds: 10,
      );
      final s = ShareCardSummary.fromRecord(short);
      expect(s.kmText, '0.02');
      expect(s.paceText, '--');
    });
  });

  group('공유 카드 미리보기 위젯', () {
    testWidgets('기본 배경 위에 큰 거리 · 페이스 · 시간 · 날짜 · 제목 · SparkRun 워터마크를 그린다',
        (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: Center(
              child: ShareCardPreview(record: record),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('share-card-default-bg')), findsOneWidget);
      expect(find.byKey(const ValueKey('share-card-photo')), findsNothing);
      expect(find.text('5.00'), findsOneWidget);
      expect(find.text('KM'), findsOneWidget);
      expect(find.text("5'00\""), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);
      expect(find.text('2026. 12. 25.'), findsOneWidget);
      expect(find.text('금요일 아침 러닝'), findsOneWidget);
      expect(find.text('SPARKRUN · 3D RUNNING TRACKER'), findsOneWidget);
      expect(find.text('SparkRun'), findsOneWidget);
    });

    testWidgets('앨범 사진 바이트가 있으면 기본 배경 대신 사진을 배경으로 그린다', (tester) async {
      _usePhoneSize(tester);
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: Center(
              child: ShareCardPreview(record: record, backgroundBytes: _tinyPng),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('share-card-photo')), findsOneWidget);
      expect(find.byKey(const ValueKey('share-card-default-bg')), findsNothing);
    });
  });

  group('공유 카드 화면 · PNG 내보내기', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('run3d_share_card_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    testWidgets('앨범 사진을 고르면 배경에 적용되고 기본 배경으로 되돌릴 수 있다', (tester) async {
      _usePhoneSize(tester);
      var pickCalls = 0;
      await tester.pumpWidget(
        _host(
          ShareCardScreen(
            record: record,
            directoryProvider: () async => tempDir,
            pickImage: () async {
              pickCalls++;
              // 위젯 테스트의 FakeAsync 안에서 실제 파일 IO 없이 바이트를 돌려준다.
              return XFile.fromData(
                _tinyPng,
                name: 'pick.png',
                mimeType: 'image/png',
              );
            },
            shareFile: (file, text) async {},
          ),
        ),
      );

      expect(find.byKey(const ValueKey('share-card-default-bg')), findsOneWidget);
      expect(find.text('공유 카드'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('share-pick-photo')));
      await tester.pumpAndSettle();
      expect(pickCalls, 1);
      expect(find.byKey(const ValueKey('share-card-photo')), findsOneWidget);
      expect(find.byKey(const ValueKey('share-card-default-bg')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('share-clear-photo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('share-card-default-bg')), findsOneWidget);
      expect(find.byKey(const ValueKey('share-card-photo')), findsNothing);
    });

    testWidgets('공유하기를 누르면 PNG 를 렌더링해 파일로 저장하고 공유 함수로 넘긴다', (tester) async {
      _usePhoneSize(tester);
      XFile? sharedFile;
      String? sharedText;
      var captureCalls = 0;
      Uint8List? writtenBytes;
      await tester.pumpWidget(
        _host(
          ShareCardScreen(
            record: record,
            directoryProvider: () async => tempDir,
            pickImage: () async => null,
            captureCard: (key) async {
              captureCalls++;
              return _tinyPng;
            },
            writeCard: (bytes, id) async {
              writtenBytes = bytes;
              final f = File('${tempDir.path}/run3d_$id.png');
              f.writeAsBytesSync(bytes, flush: true);
              return f;
            },
            shareFile: (file, text) async {
              sharedFile = file;
              sharedText = text;
            },
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('share-submit-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(captureCalls, 1);
      expect(writtenBytes, _tinyPng);
      expect(sharedFile, isNotNull);
      expect(sharedFile!.mimeType, 'image/png');
      expect(sharedText, contains('5.00 KM'));
      expect(sharedFile!.path, endsWith('run3d_20261225063000.png'));
      final outFile = File(sharedFile!.path);
      expect(outFile.existsSync(), isTrue);
      expect(outFile.readAsBytesSync(), _tinyPng);
    });

    testWidgets('RepaintBoundary 공유 카드를 실제 PNG(1080×1350)로 렌더링한다', (tester) async {
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        _host(
          Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: ShareCardPreview(record: record),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.runAsync(() async {
        final bytes = await captureShareCard(boundaryKey);
        // PNG 시그니처.
        expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
        expect(bytes.length, greaterThan(1000));
        // IHDR 폭·높이 (빅엔디언). 360×450 논리 px × 3배 = 1080×1350.
        final width = (bytes[16] << 24) |
            (bytes[17] << 16) |
            (bytes[18] << 8) |
            bytes[19];
        final height = (bytes[20] << 24) |
            (bytes[21] << 16) |
            (bytes[22] << 8) |
            bytes[23];
        expect(width, 1080);
        expect(height, 1350);

        final file = await writeShareCardPng(
          bytes,
          record.id,
          directoryProvider: () async => tempDir,
        );
        expect(await file.exists(), isTrue);
        expect((await file.readAsBytes()).length, bytes.length);
      });
    });

    testWidgets('captureShareCard 는 RepaintBoundary 가 없으면 오류를 던지고, 저장 파일명은 안전한 문자만 쓴다',
        (tester) async {
      await tester.pumpWidget(_host(const SizedBox()));
      await tester.runAsync(() async {
        await expectLater(
          () => captureShareCard(GlobalKey()),
          throwsA(isA<StateError>()),
        );
        final file = await writeShareCardPng(
          _tinyPng,
          'id/with:weird*chars',
          directoryProvider: () async => tempDir,
        );
        expect(file.path,
            endsWith('share_cards/run3d_id_with_weird_chars.png'));
        expect(await file.exists(), isTrue);
      });
    });
  });
}
