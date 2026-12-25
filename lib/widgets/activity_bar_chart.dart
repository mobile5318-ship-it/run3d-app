import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../services/activity_stats.dart';

/// 활동 화면의 일별/월별 막대 그래프 (나이키 런 클럽 스타일).
///
/// - 세로축: 최대값 · 절반 · `0 km`
/// - 점선: 러닝 1회당 평균 거리
/// - 막대: 기간별 거리(km)
class ActivityBarChart extends StatelessWidget {
  final List<ActivityBucket> buckets;
  final double? averageLineKm;
  final List<String?>? xLabels;
  final double height;

  const ActivityBarChart({
    super.key,
    required this.buckets,
    this.averageLineKm,
    this.xLabels,
    this.height = 170,
  });

  @override
  Widget build(BuildContext context) {
    final dataMax = buckets.fold<double>(
      0,
      (m, b) => math.max(m, b.distanceKm),
    );
    final line = averageLineKm ?? 0;
    final axisMax = _niceMax(math.max(dataMax, line));
    final half = axisMax / 2;

    return Column(
      key: const ValueKey('activity-bar-chart'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 38,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_fmt(axisMax), style: _axisStyle),
                    Text(_fmt(half), style: _axisStyle),
                    const Text('0 km', style: _axisStyle),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _ChartGridPainter(
                          lineFraction:
                              line > 0 && axisMax > 0 ? line / axisMax : null,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final b in buckets)
                            Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 1.5),
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    key: ValueKey(
                                      'activity-bar-${b.start.millisecondsSinceEpoch}',
                                    ),
                                    height: b.distanceKm <= 0
                                        ? 0
                                        : math.max(
                                            2.0,
                                            (b.distanceKm / axisMax)
                                                    .clamp(0.0, 1.0) *
                                                (height - 2),
                                          ),
                                    decoration: BoxDecoration(
                                      color: AppColors.teal,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(4),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const SizedBox(width: 44),
            Expanded(
              child: Row(
                children: [
                  for (var i = 0; i < buckets.length; i++)
                    Expanded(
                      child: Text(
                        _labelAt(i),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: _axisStyle,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _labelAt(int i) {
    if (xLabels == null) return buckets[i].label;
    if (i >= xLabels!.length) return '';
    return xLabels![i] ?? '';
  }

  static const TextStyle _axisStyle = TextStyle(
    color: AppColors.textSecondary,
    fontSize: 10,
    fontWeight: FontWeight.w600,
  );

  static String _fmt(double v) {
    if ((v - v.roundToDouble()).abs() < 0.05) return v.round().toString();
    return v.toStringAsFixed(1);
  }

  static double _niceMax(double v) {
    if (!v.isFinite || v <= 0) return 5;
    final exponent = (math.log(v) / math.ln10).floor();
    final magnitude = math.pow(10, exponent).toDouble();
    final steps = v / magnitude;
    const nice = [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0];
    for (final n in nice) {
      if (steps <= n + 1e-9) return n * magnitude;
    }
    return 10 * magnitude;
  }
}

class _ChartGridPainter extends CustomPainter {
  final double? lineFraction;

  _ChartGridPainter({this.lineFraction});

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    canvas.drawLine(Offset.zero, Offset(size.width, 0), grid);
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      grid,
    );
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      grid,
    );

    final line = lineFraction;
    if (line != null && line > 0 && line <= 1) {
      final y = size.height * (1 - line);
      final paint = Paint()
        ..color = AppColors.textSecondary.withValues(alpha: 0.7)
        ..strokeWidth = 1.2;
      const dash = 5.0;
      var x = 0.0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + dash, size.width), y),
          paint,
        );
        x += dash * 2;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChartGridPainter old) {
    return old.lineFraction != lineFraction;
  }
}
