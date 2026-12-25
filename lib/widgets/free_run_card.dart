import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_data.dart';
import '../services/run_progress.dart';

/// 자유 러닝(목표 없음) 화면의 HUD 카드.
///
/// 목표 대비 현황 카드 대신 거리 · 시간 · 평균 페이스와 1km 구간 기록 칩,
/// 최근 음성 안내만 깔끔하게 보여 준다.
class FreeRunCard extends StatelessWidget {
  /// 누적 거리(m).
  final double distanceMeters;

  /// 일시정지를 제외한 경과 시간(초).
  final double elapsedSeconds;

  /// 1km 구간 기록 (오래된 순).
  final List<KmSplit> splits;

  /// 가장 최근 음성 안내 문구.
  final String? lastAnnouncement;

  const FreeRunCard({
    super.key,
    required this.distanceMeters,
    required this.elapsedSeconds,
    required this.splits,
    this.lastAnnouncement,
  });

  double get _distanceKm =>
      (distanceMeters.isFinite && distanceMeters > 0) ? distanceMeters / 1000.0 : 0.0;

  double get _elapsed =>
      (elapsedSeconds.isFinite && elapsedSeconds > 0) ? elapsedSeconds : 0.0;

  /// 평균 페이스(초/km). 거리가 너무 짧으면 null.
  double? get _averagePace {
    if (distanceMeters < 50.0 || _elapsed < 1.0) return null;
    return _elapsed / (distanceMeters / 1000.0);
  }

  @override
  Widget build(BuildContext context) {
    final recentSplits =
        splits.length > 4 ? splits.sublist(splits.length - 4) : splits;
    final pace = _averagePace;
    return Container(
      key: const ValueKey('free-run-card'),
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: BoxDecoration(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            children: [
              Icon(Icons.directions_run_rounded,
                  size: 15, color: AppColors.teal),
              SizedBox(width: 6),
              Text(
                '자유 러닝',
                key: ValueKey('free-run-title'),
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  '목표 없이 달리는 중',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  valueKey: const ValueKey('free-run-distance'),
                  label: '거리',
                  value: _distanceKm.toStringAsFixed(2),
                  unit: 'km',
                ),
              ),
              Expanded(
                child: _Metric(
                  valueKey: const ValueKey('free-run-elapsed'),
                  label: '경과 시간',
                  value: RunData.formatDuration(_elapsed),
                  unit: '',
                ),
              ),
              Expanded(
                child: _Metric(
                  valueKey: const ValueKey('free-run-pace'),
                  label: '평균 페이스',
                  value: pace == null ? '--' : RunData.formatPace(pace),
                  unit: pace == null ? '' : '/km',
                  valueColor: AppColors.teal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          SizedBox(
            height: 24,
            child: recentSplits.isEmpty
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '1km 통과 기록을 기다리는 중...',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recentSplits.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final split = recentSplits[index];
                      final last = index == recentSplits.length - 1;
                      return Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: last
                              ? AppColors.teal.withValues(alpha: 0.18)
                              : const Color(0xFF0D131B),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: last
                                ? AppColors.teal.withValues(alpha: 0.6)
                                : AppColors.cardBorder,
                          ),
                        ),
                        child: Text(
                          split.chipLabel,
                          style: TextStyle(
                            color: last
                                ? AppColors.tealBright
                                : AppColors.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (lastAnnouncement != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.campaign_rounded,
                    size: 13, color: AppColors.textMuted),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '최근 안내: $lastAnnouncement',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final Key valueKey;
  final String label;
  final String value;
  final String unit;
  final Color? valueColor;

  const _Metric({
    required this.valueKey,
    required this.label,
    required this.value,
    required this.unit,
    this.valueColor,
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
                key: valueKey,
                style: TextStyle(
                  color: valueColor ?? AppColors.textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  letterSpacing: -0.4,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 3),
                Text(
                  unit,
                  style: TextStyle(
                    color: valueColor ?? AppColors.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}
