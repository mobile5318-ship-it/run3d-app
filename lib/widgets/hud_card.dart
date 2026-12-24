import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

/// 상단 반투명 다크 HUD 카드 (2행 × 3열).
/// 1행: 누적 거리 · 현재 페이스(청록) · 경과 시간
/// 2행: 현재 고도 · 케이던스 · 심박(붉은색)
class HudCard extends StatelessWidget {
  final String distance;
  final String pace;
  final String elapsed;
  final String elevation;
  final String cadence;
  final String heartRate;

  const HudCard({
    super.key,
    required this.distance,
    required this.pace,
    required this.elapsed,
    required this.elevation,
    required this.cadence,
    required this.heartRate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF2161E2A), Color(0xE60D131B)],
        ),
        border: Border.all(color: AppColors.cardBorder, width: 1),
        boxShadow: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Metric(
                  value: distance,
                  unit: 'km',
                  label: '누적 거리',
                ),
              ),
              Expanded(
                child: _Metric(
                  value: pace,
                  unit: '/km',
                  label: '현재 페이스',
                  valueColor: AppColors.teal,
                ),
              ),
              Expanded(
                child: _Metric(
                  value: elapsed,
                  unit: '',
                  label: '경과 시간',
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Metric(value: elevation, unit: 'm', label: '현재 고도', compact: true),
              ),
              Expanded(
                child: _Metric(value: cadence, unit: 'spm', label: '케이던스', compact: true),
              ),
              Expanded(
                child: _Metric(
                  value: heartRate,
                  unit: 'bpm',
                  label: '심박',
                  valueColor: AppColors.heart,
                  compact: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String value;
  final String unit;
  final String label;
  final Color? valueColor;
  final bool compact;

  const _Metric({
    required this.value,
    required this.unit,
    required this.label,
    this.valueColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: valueColor ?? AppColors.textPrimary,
                  fontSize: compact ? 24 : 30,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  letterSpacing: -0.6,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: TextStyle(
                    color: valueColor ?? AppColors.textSecondary,
                    fontSize: compact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w500,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}
