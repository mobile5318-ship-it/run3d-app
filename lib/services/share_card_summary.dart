import '../models/run_data.dart';
import '../models/run_record.dart';

/// 완주 기록 공유 카드에 얹을 텍스트 요약 (v1.7.0).
///
/// 나이키 런 클럽 스타일 카드에 표시할 큰 거리 · 페이스 · 시간 · 날짜 · 제목을
/// 한 곳에서 계산해 위젯과 테스트가 같은 값을 쓰게 한다.
class ShareCardSummary {
  /// 큰 거리 숫자. 예: `5.00`
  final String kmText;

  /// 거리 단위. 예: `KM`
  final String kmUnit;

  /// 평균 페이스. 예: `5'30"`
  final String paceText;

  /// 운동 시간. 예: `27:30`
  final String durationText;

  /// 날짜. 예: `2026. 12. 25.`
  final String dateText;

  /// 활동 제목.
  final String title;

  /// 칼로리 추정. 예: `218 KCAL`
  final String caloriesText;

  const ShareCardSummary({
    required this.kmText,
    this.kmUnit = 'KM',
    required this.paceText,
    required this.durationText,
    required this.dateText,
    required this.title,
    required this.caloriesText,
  });

  /// `2026. 12. 25.` 형식.
  static String formatDate(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}. ${two(t.month)}. ${two(t.day)}.';
  }

  factory ShareCardSummary.fromRecord(RunRecord record) {
    return ShareCardSummary(
      kmText: record.distanceKm.toStringAsFixed(2),
      paceText: RunData.formatPaceQuoted(record.averagePaceSecondsPerKm),
      durationText: RunData.formatDurationClock(record.elapsedSeconds),
      dateText: formatDate(record.activityTime),
      title: record.title,
      caloriesText: '${record.estimatedCalories} KCAL',
    );
  }

  /// SNS 공유 시 함께 보낼 한 줄 텍스트.
  String shareText() =>
      'SparkRun 러닝 기록 · $kmText $kmUnit · $durationText · 평균 페이스 $paceText/km';
}
