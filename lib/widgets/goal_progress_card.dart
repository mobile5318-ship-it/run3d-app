import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../services/run_progress.dart';

/// 실시간 러닝 화면의 '목표 대비 현황' 카드.
///
/// - 목표 거리 대비 진행 막대 · 남은 거리/시간 · 평균 페이스 비교
/// - 1km 구간 기록 칩 (최근 4개)
/// - 최근 안내 문구
///
/// (v1.5.0: 음성 안내는 항상 켜져 있으므로 음성 ON/OFF 토글을 없앴다.)
class GoalProgressCard extends StatelessWidget {
  final GoalProgress progress;
  final List<KmSplit> splits;
  final String? lastAnnouncement;

  const GoalProgressCard({
    super.key,
    required this.progress,
    required this.splits,
    this.lastAnnouncement,
  });

  @override
  Widget build(BuildContext context) {
    final recentSplits =
        splits.length > 4 ? splits.sublist(splits.length - 4) : splits;
    final fraction = progress.fraction;
    final paceColor = progress.paceDeltaSecondsPerKm == null
        ? AppColors.textSecondary
        : progress.paceDeltaSecondsPerKm! <= 0
            ? AppColors.teal
            : const Color(0xFFFFC857);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 9),
      decoration: BoxDecoration(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                progress.goalReached
                    ? Icons.emoji_events_rounded
                    : Icons.flag_rounded,
                size: 15,
                color: progress.goalReached
                    ? AppColors.tealBright
                    : AppColors.teal,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  progress.headline,
                  key: const ValueKey('goal-progress-headline'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
          if (fraction != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.teal),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  progress.detail,
                  key: const ValueKey('goal-progress-detail'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                progress.paceText,
                key: const ValueKey('goal-progress-pace'),
                style: TextStyle(
                  color: paceColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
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
