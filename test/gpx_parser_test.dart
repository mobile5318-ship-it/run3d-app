import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:run3d/models/run_data.dart';
import 'package:run3d/services/gpx_parser.dart';

void main() {
  group('GpxParser', () {
    test('샘플 GPX를 파싱하면 5km·확장 태그·1km 마커가 계산된다', () {
      final content = File('assets/sample_run.gpx').readAsStringSync();
      final data = GpxParser.parse(content, fileName: 'sample_run.gpx');

      expect(data.title, '2026.12.05 새벽 러닝');
      expect(data.device, 'Amazfit T-Rex 3');
      expect(data.length, greaterThan(100));
      expect(data.totalDistance, closeTo(5000, 60));
      expect(data.totalElapsed, closeTo(1797, 30));
      expect(data.kmMarkers.map((m) => m.km).toList(), [1, 2, 3, 4, 5]);
      expect(data.points.first.hr, isNotNull);
      expect(data.points.first.cadence, isNotNull);
      expect(data.maxEle, greaterThan(data.minEle));

      final pace = data.paces[data.length ~/ 2];
      expect(pace, isNotNull);
      expect(pace!, inInclusiveRange(120, 1800));
    });

    test('제목·타임스탬프가 없는 GPX도 파일명으로 제목을 만든다', () {
      const gpx = '''<?xml version="1.0"?>
<gpx version="1.1" creator="TestApp" xmlns="http://www.topografix.com/GPX/1/1">
  <trk><trkseg>
    <trkpt lat="36.0500" lon="129.3600"><ele>10</ele></trkpt>
    <trkpt lat="36.0510" lon="129.3600"><ele>12</ele></trkpt>
    <trkpt lat="36.0520" lon="129.3600"><ele>14</ele></trkpt>
  </trkseg></trk>
</gpx>''';
      final data = GpxParser.parse(gpx, fileName: 'morning_run.gpx');
      expect(data.title, 'morning run');
      expect(data.device, 'TestApp');
      expect(data.length, 3);
      expect(data.totalDistance, greaterThan(200));
      expect(data.totalElapsed, greaterThan(0));
    });

    test('GPX가 아니면 예외를 던진다', () {
      expect(
        () => GpxParser.parse('<html>not gpx</html>'),
        throwsA(isA<GpxParseException>()),
      );
      expect(
        () => GpxParser.parse('   '),
        throwsA(isA<GpxParseException>()),
      );
    });

    test('표시용 포맷', () {
      expect(RunData.formatDuration(37), '0:37');
      expect(RunData.formatDuration(28 * 60 + 25), '28:25');
      expect(RunData.formatDuration(88 * 60 + 58), '88:58');
      expect(RunData.formatPace(530), '8:50');
      expect(RunData.formatPace(null), '0:00');
    });
  });
}
