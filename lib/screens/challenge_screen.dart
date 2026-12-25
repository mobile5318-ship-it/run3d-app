import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_challenge.dart';
import '../services/challenge_repository.dart';
import '../services/challenge_service.dart';
import '../services/run_history_repository.dart';
import '../widgets/stamp_badge.dart';
import '../widgets/stamp_earned_dialog.dart';

/// 챌린지 & 스탬프 보상 화면 (`🏆 챌린지`) — 나이키 런 클럽 '챌린지' 탭 스타일 (v1.6.0).
///
/// 주간 5K/10K/15K · 월간 25K/30K/100K · 첫 러닝/연속 러닝 퀘스트의 진행률과
/// 남은 거리·남은 일수를 보여 주고, 목표를 달성하면 스탬프를 지급해
/// "스탬프 획득!" 축하 연출을 띄운다. 보유 스탬프함은 로컬에 영구 저장된다.
class ChallengeScreen extends StatefulWidget {
  final RunHistoryRepository history;
  final ChallengeRepository challenges;
  final DateTime Function()? now;

  /// 화면을 열었을 때 새로 달성한 챌린지가 있으면 축하 연출을 띄운다.
  final bool celebrateNewStamps;

  const ChallengeScreen({
    super.key,
    required this.history,
    required this.challenges,
    this.now,
    this.celebrateNewStamps = true,
  });

  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  List<ChallengeProgress> _progress = const [];
  bool _loading = true;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    if (!widget.history.isLoaded) await widget.history.load();
    if (!widget.challenges.isLoaded) await widget.challenges.load();
    final now = _now();
    // v1.7.0: 참여하기를 누르지 않은 챌린지도 목표를 달성하면 자동 참여 + 스탬프 지급.
    final fresh = await ChallengeService.awardForRecords(
      records: widget.history.records,
      stamps: widget.challenges.stamps,
      now: now,
      joinCompleted: widget.challenges.joinAll,
      addStamps: widget.challenges.addStamps,
    );
    if (fresh.isNotEmpty && widget.celebrateNewStamps) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(showStampEarnedDialog(context, fresh));
      });
    }
    final progress = ChallengeService.evaluate(
      records: widget.history.records,
      stamps: widget.challenges.stamps,
      now: now,
    );
    if (!mounted) return;
    setState(() {
      _progress = progress;
      _loading = false;
    });
  }

  Future<void> _toggleJoin(ChallengeProgress p) async {
    final joined = widget.challenges.isJoined(p.uniqueId);
    if (!joined) {
      // v1.7.0: 참여하기 버튼은 확인 팝업에서 '예'를 눌러야 참여된다.
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const ValueKey('challenge-join-dialog'),
          backgroundColor: AppColors.card,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.cardBorder),
          ),
          title: Row(
            children: [
              const Icon(Icons.emoji_events_rounded,
                  size: 21, color: AppColors.teal),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.challenge.title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            '이 챌린지에 참여하시겠습니까?',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('challenge-join-no'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                '아니오',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            FilledButton(
              key: const ValueKey('challenge-join-yes'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.teal,
                foregroundColor: const Color(0xFF04141A),
                textStyle:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('예'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await widget.challenges.toggleJoin(p.uniqueId);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final stamps = widget.challenges.stamps;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Row(
          children: [
            Icon(Icons.emoji_events_rounded, color: AppColors.teal, size: 22),
            SizedBox(width: 8),
            Text(
              '챌린지',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.teal),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
              children: [
                _buildStampHeader(stamps),
                const SizedBox(height: 10),
                _buildStampCollection(stamps),
                const SizedBox(height: 26),
                const Text(
                  '챌린지 참여하기',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '기간 안에 목표 거리를 달성하면 스탬프가 찍혀요.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                _buildGroup('주간 챌린지', ChallengePeriod.weekly),
                _buildGroup('월간 챌린지', ChallengePeriod.monthly),
                _buildGroup('도전 과제', ChallengePeriod.quest),
              ],
            ),
    );
  }

  Widget _buildStampHeader(List<RunStamp> stamps) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            '내 스탬프함',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        Container(
          key: const ValueKey('stamp-count'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.teal.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.teal.withValues(alpha: 0.5)),
          ),
          child: Text(
            '${stamps.length}개',
            style: const TextStyle(
              color: AppColors.teal,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStampCollection(List<RunStamp> stamps) {
    if (stamps.isEmpty) {
      return Container(
        key: const ValueKey('stamp-empty'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: const Column(
          children: [
            Icon(Icons.military_tech_rounded,
                color: AppColors.textMuted, size: 30),
            SizedBox(height: 6),
            Text(
              '아직 모은 스탬프가 없어요.',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 3),
            Text(
              '챌린지 목표를 달성하면 여기에 도장이 찍혀요.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      );
    }
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        for (final stamp in stamps)
          SizedBox(
            key: ValueKey('stamp-${stamp.id}'),
            width: 82,
            child: Column(
              children: [
                StampBadge(label: stamp.badge, size: 58),
                const SizedBox(height: 5),
                Text(
                  stamp.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '${stamp.earnedAt.month}.${stamp.earnedAt.day}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildGroup(String title, ChallengePeriod period) {
    final items = _progress.where((p) => p.challenge.period == period).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ),
          for (final p in items) _buildChallengeCard(p),
        ],
      ),
    );
  }

  Widget _buildChallengeCard(ChallengeProgress p) {
    final joined = widget.challenges.isJoined(p.uniqueId);
    final earned = p.stampEarned;
    final highlight = earned || p.completed;
    return Container(
      key: ValueKey('challenge-${p.challenge.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlight
              ? AppColors.teal.withValues(alpha: 0.55)
              : AppColors.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StampBadge(
                label: p.challenge.badge,
                size: 54,
                earned: highlight,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.challenge.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.challenge.description,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              key: ValueKey(
                                'challenge-progress-${p.challenge.id}',
                              ),
                              value: p.fraction,
                              minHeight: 6,
                              backgroundColor: const Color(0xFF18222E),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                highlight ? AppColors.tealBright : AppColors.teal,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          p.percentText,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      p.statusText,
                      key: ValueKey('challenge-status-${p.challenge.id}'),
                      style: TextStyle(
                        color: highlight
                            ? AppColors.tealBright
                            : AppColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (earned)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded,
                          size: 13, color: AppColors.teal),
                      SizedBox(width: 4),
                      Text(
                        '스탬프 획득',
                        style: TextStyle(
                          color: AppColors.teal,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              if (joined)
                OutlinedButton.icon(
                  key: ValueKey('challenge-join-${p.challenge.id}'),
                  onPressed: () => _toggleJoin(p),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.teal,
                    side: BorderSide(color: AppColors.teal.withValues(alpha: 0.6)),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 15),
                  label: const Text(
                    '참여 중',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                )
              else
                FilledButton(
                  key: ValueKey('challenge-join-${p.challenge.id}'),
                  onPressed: () => _toggleJoin(p),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.teal,
                    foregroundColor: const Color(0xFF04141A),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  child: const Text('참여하기'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
