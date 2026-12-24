import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_data.dart';

/// 하단 실시간 듀얼 그래프.
/// 고도(파란 선 + 반투명 채움)와 페이스(청록 선)를 거리 축 위에 겹쳐 그리고,
/// 현재 재생 지점에 수직선과 흰 점을 표시한다.
class ElevationPaceChart extends StatelessWidget {
  final RunData data;
  final int index;

  const ElevationPaceChart({
    super.key,
    required this.data,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final safeIndex = index.clamp(0, data.length - 1);
    final current = RunData.formatDuration(data.elapsed[safeIndex]);
    final total = RunData.formatDuration(data.totalElapsed);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.chartBackgroundTop, AppColors.chartBackgroundBottom],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _Legend(color: AppColors.elevationBlue, label: '고도'),
              const SizedBox(width: 12),
              const _Legend(color: AppColors.teal, label: '페이스'),
              const Spacer(),
              Text(
                current,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
              Text(
                ' / $total',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: _DualGraphPainter(data: data, index: safeIndex),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;

  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 2,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: color.withValues(alpha: 0.9),
            fontSize: 10,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

class _DualGraphPainter extends CustomPainter {
  final RunData data;
  final int index;

  _DualGraphPainter({required this.data, required this.index});

  @override
  void paint(Canvas canvas, Size size) {
    final n = data.length;
    final total = data.totalDistance;
    if (n < 2 || total <= 0 || size.width <= 1 || size.height <= 1) return;

    const labelHeight = 13.0;
    final plotW = size.width;
    final plotH = math.max(1.0, size.height - labelHeight);

    double xOf(double dist) => (dist / total).clamp(0.0, 1.0) * plotW;

    // 고도 스케일
    var minEle = data.minEle;
    var maxEle = data.maxEle;
    if (maxEle - minEle < 8) {
      final mid = (maxEle + minEle) / 2;
      minEle = mid - 4;
      maxEle = mid + 4;
    }
    double yOfEle(double e) =>
        plotH - 3 - ((e - minEle) / (maxEle - minEle)).clamp(0.0, 1.0) * (plotH - 6);

    // 페이스 스케일 (빠를수록 위쪽)
    final valid = data.paces.whereType<double>().toList()..sort();
    var minPace = 240.0;
    var maxPace = 480.0;
    if (valid.isNotEmpty) {
      minPace = valid[((valid.length - 1) * 0.05).floor().clamp(0, valid.length - 1)];
      maxPace = valid[((valid.length - 1) * 0.95).floor().clamp(0, valid.length - 1)];
    }
    if (maxPace - minPace < 30) {
      final mid = (maxPace + minPace) / 2;
      minPace = mid - 15;
      maxPace = mid + 15;
    }
    double yOfPace(double p) =>
        3 + ((p - minPace) / (maxPace - minPace)).clamp(0.0, 1.0) * (plotH - 6);

    // 고도 경로 + 채움 경로
    final elePath = Path();
    final eleFill = Path();
    for (var i = 0; i < n; i++) {
      final x = xOf(data.distances[i]);
      final y = yOfEle(data.points[i].ele);
      if (i == 0) {
        elePath.moveTo(x, y);
        eleFill.moveTo(x, plotH);
        eleFill.lineTo(x, y);
      } else {
        elePath.lineTo(x, y);
        eleFill.lineTo(x, y);
      }
    }
    eleFill
      ..lineTo(xOf(total), plotH)
      ..close();

    // 페이스 경로 (값이 없는 구간은 건너뛴다)
    final pacePath = Path();
    var paceStarted = false;
    for (var i = 0; i < n; i++) {
      final p = data.paces[i];
      if (p == null) {
        paceStarted = false;
        continue;
      }
      final x = xOf(data.distances[i]);
      final y = yOfPace(p);
      if (!paceStarted) {
        pacePath.moveTo(x, y);
        paceStarted = true;
      } else {
        pacePath.lineTo(x, y);
      }
    }

    // 전체 그래프를 어두운 톤으로 먼저 그린다.
    _drawGraph(canvas, plotW, plotH, elePath, eleFill, pacePath, 0.28);

    // 현재 재생 지점까지는 밝게 다시 그린다.
    final safeIndex = index.clamp(0, n - 1);
    final curX = xOf(data.distances[safeIndex]);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, curX, plotH));
    _drawGraph(canvas, plotW, plotH, elePath, eleFill, pacePath, 1.0);
    canvas.restore();

    // 현재 위치 수직선
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(curX, 0), Offset(curX, plotH), linePaint);

    // 흰 점 (고도 + 페이스)
    final eleDot = Offset(curX, yOfEle(data.points[safeIndex].ele));
    canvas.drawCircle(
      eleDot,
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.28),
    );
    canvas.drawCircle(eleDot, 3.2, Paint()..color = Colors.white);

    final pace = data.paces[safeIndex];
    if (pace != null) {
      canvas.drawCircle(
        Offset(curX, yOfPace(pace)),
        2.8,
        Paint()..color = Colors.white,
      );
    }

    // 거리(km) 축 라벨
    final totalKm = (total / 1000.0).floor();
    if (totalKm > 0 && plotH > 10) {
      final spacing = plotW / totalKm;
      final step = spacing >= 16 ? 1 : (spacing >= 8 ? 2 : 5);
      for (var km = step; km <= totalKm; km += step) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$km',
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 9,
              fontWeight: FontWeight.w500,
              height: 1.0,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final x = xOf(km * 1000.0);
        final dx = (x - tp.width / 2)
            .clamp(0.0, math.max(0.0, plotW - tp.width))
            .toDouble();
        tp.paint(canvas, Offset(dx, plotH + 2));
      }
    }
  }

  void _drawGraph(
    Canvas canvas,
    double plotW,
    double plotH,
    Path elePath,
    Path eleFill,
    Path pacePath,
    double brightness,
  ) {
    final fillPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, 0),
        Offset(0, plotH),
        [
          AppColors.elevationBlue.withValues(alpha: 0.34 * brightness),
          AppColors.elevationBlueDeep.withValues(alpha: 0.02 * brightness),
        ],
        [0.0, 1.0],
      );
    canvas.drawPath(eleFill, fillPaint);

    final eleStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = AppColors.elevationBlue.withValues(alpha: 0.45 + 0.5 * brightness);
    canvas.drawPath(elePath, eleStroke);

    final paceStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = AppColors.teal.withValues(alpha: 0.4 + 0.6 * brightness);
    canvas.drawPath(pacePath, paceStroke);
  }

  @override
  bool shouldRepaint(covariant _DualGraphPainter oldDelegate) {
    return !identical(oldDelegate.data, data) || oldDelegate.index != index;
  }
}
