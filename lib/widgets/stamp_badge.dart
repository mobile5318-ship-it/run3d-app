import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

/// 챌린지 스탬프 도장 (육각형 배지). 획득하면 청록색, 미획득이면 어두운 회색.
class StampBadge extends StatelessWidget {
  final String label;
  final double size;
  final bool earned;

  const StampBadge({
    super.key,
    required this.label,
    this.size = 56,
    this.earned = true,
  });

  @override
  Widget build(BuildContext context) {
    final fill = earned ? AppColors.teal : const Color(0xFF1A2430);
    final border = earned
        ? AppColors.tealBright
        : AppColors.textMuted.withValues(alpha: 0.55);
    final textColor = earned ? const Color(0xFF04141A) : AppColors.textMuted;
    return Semantics(
      label: earned ? '스탬프 $label' : '미획득 스탬프 $label',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _HexBadgePainter(fill: fill, border: border),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: size * 0.30,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    letterSpacing: -0.5,
                  ),
                ),
                SizedBox(height: size * 0.04),
                Icon(
                  earned ? Icons.check_rounded : Icons.lock_outline_rounded,
                  size: size * 0.22,
                  color: textColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HexBadgePainter extends CustomPainter {
  final Color fill;
  final Color border;

  _HexBadgePainter({required this.fill, required this.border});

  @override
  void paint(Canvas canvas, Size size) {
    final path = _hexPath(size);
    canvas.drawPath(path, Paint()..color = fill);
    final stroke = math.max(2.0, size.width * 0.05);
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final inset = size.width * 0.10;
    final inner = _hexPath(
      Size(size.width - inset * 2, size.height - inset * 2),
      offset: Offset(inset, inset),
    );
    canvas.drawPath(
      inner,
      Paint()
        ..color = border.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  Path _hexPath(Size size, {Offset offset = Offset.zero}) {
    final w = size.width;
    final h = size.height;
    final points = [
      Offset(w * 0.5, 0),
      Offset(w, h * 0.25),
      Offset(w, h * 0.75),
      Offset(w * 0.5, h),
      Offset(0, h * 0.75),
      Offset(0, h * 0.25),
    ];
    final path = Path();
    path.moveTo(offset.dx + points.first.dx, offset.dy + points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(offset.dx + p.dx, offset.dy + p.dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _HexBadgePainter old) {
    return old.fill != fill || old.border != border;
  }
}
