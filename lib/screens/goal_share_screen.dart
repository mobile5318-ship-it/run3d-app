import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app_colors.dart';
import '../services/goal_share_service.dart';

/// `≡` 메뉴 > 함께 달리기 (목표 공유) 화면 (v1.9.0).
///
/// 로그인 없이 익명 프로필(기기에서 만든 memberId + 닉네임)과 6자리 방 코드
/// (`RUN-XXXX`)로 방을 만들거나 참여해, 이번 주 · 이번 달 목표 달성률을
/// 친구들과 실시간으로 함께 본다.
class GoalShareScreen extends StatefulWidget {
  final GoalShareController controller;

  /// 자동 새로고침 주기. null 이면 자동 새로고침을 하지 않는다 (테스트용).
  final Duration? pollInterval;

  const GoalShareScreen({
    super.key,
    required this.controller,
    this.pollInterval = const Duration(seconds: 10),
  });

  @override
  State<GoalShareScreen> createState() => _GoalShareScreenState();
}

class _GoalShareScreenState extends State<GoalShareScreen> {
  final TextEditingController _nickname = TextEditingController();
  final TextEditingController _weekly = TextEditingController();
  final TextEditingController _monthly = TextEditingController();
  final TextEditingController _code = TextEditingController();
  Timer? _pollTimer;
  bool _formFilled = false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.enter());
    final interval = widget.pollInterval;
    if (interval != null) {
      _pollTimer = Timer.periodic(interval, (_) {
        if (!mounted) return;
        if (!widget.controller.hasRoom || widget.controller.busy) return;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) return;
        unawaited(widget.controller.refresh());
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _nickname.dispose();
    _weekly.dispose();
    _monthly.dispose();
    _code.dispose();
    super.dispose();
  }

  void _fillFormFromProfile(GoalShareProfile profile) {
    if (_formFilled) return;
    _formFilled = true;
    _nickname.text = profile.nickname;
    _weekly.text = GoalShareFormat.goal(profile.weeklyGoalKm);
    _monthly.text = GoalShareFormat.goal(profile.monthlyGoalKm);
  }

  double _parseGoal(TextEditingController controller, double fallback) {
    final parsed = double.tryParse(controller.text.trim());
    if (parsed == null || !parsed.isFinite || parsed <= 0) return fallback;
    return parsed;
  }

  Future<void> _onCreate() async {
    FocusScope.of(context).unfocus();
    final profile = widget.controller.profile;
    await widget.controller.createRoom(
      nickname: _nickname.text,
      weeklyGoalKm: _parseGoal(
        _weekly,
        profile?.weeklyGoalKm ?? GoalShareLocalStore.defaultWeeklyGoalKm,
      ),
      monthlyGoalKm: _parseGoal(
        _monthly,
        profile?.monthlyGoalKm ?? GoalShareLocalStore.defaultMonthlyGoalKm,
      ),
    );
  }

  Future<void> _onJoin() async {
    FocusScope.of(context).unfocus();
    final profile = widget.controller.profile;
    await widget.controller.joinRoom(
      code: _code.text,
      nickname: _nickname.text,
      weeklyGoalKm: _parseGoal(
        _weekly,
        profile?.weeklyGoalKm ?? GoalShareLocalStore.defaultWeeklyGoalKm,
      ),
      monthlyGoalKm: _parseGoal(
        _monthly,
        profile?.monthlyGoalKm ?? GoalShareLocalStore.defaultMonthlyGoalKm,
      ),
    );
  }

  Future<void> _shareInvite() async {
    final code = widget.controller.roomCode;
    final profile = widget.controller.profile;
    if (code == null || profile == null) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: GoalShareFormat.inviteText(code, profile.nickname),
          subject: 'SparkRun 함께 달리기 초대 ($code)',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _snack('공유 화면을 열지 못했어요. 방 코드를 복사해 전해 주세요.');
    }
  }

  Future<void> _copyCode() async {
    final code = widget.controller.roomCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    _snack('방 코드 $code 를 복사했어요.');
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(
              color: Color(0xFF04141A),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.teal,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _openGoalsDialog() async {
    final profile = widget.controller.profile;
    if (profile == null) return;
    final result = await showDialog<_GoalsResult>(
      context: context,
      builder: (_) => _GoalsDialog(
        weeklyGoalKm: profile.weeklyGoalKm,
        monthlyGoalKm: profile.monthlyGoalKm,
      ),
    );
    if (result == null || !mounted) return;
    await widget.controller.updateGoals(
      weeklyGoalKm: result.weeklyGoalKm,
      monthlyGoalKm: result.monthlyGoalKm,
    );
  }

  Future<void> _confirmLeave() async {
    final code = widget.controller.roomCode;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.cardBorder),
        ),
        title: const Text(
          '방에서 나갈까요?',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          '${code ?? ''} 방에서 내 현황이 사라져요. 다시 참여하려면 같은 방 코드를 입력하면 돼요.',
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              '취소',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          FilledButton(
            key: const ValueKey('goal-share-leave-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.heart,
              foregroundColor: const Color(0xFF14060A),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('나가기'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.leaveRoom();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          '함께 달리기',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            key: const ValueKey('goal-share-refresh'),
            tooltip: '새로고침',
            onPressed: widget.controller.hasRoom && !widget.controller.busy
                ? () => unawaited(widget.controller.refresh())
                : null,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final controller = widget.controller;
          final profile = controller.profile;
          if (profile == null) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.teal),
            );
          }
          _fillFormFromProfile(profile);
          if (!controller.hasRoom) {
            return _buildSetup(controller);
          }
          return _buildRoom(controller, profile);
        },
      ),
    );
  }

  // ───────────────────────── 방 만들기 · 참여 ─────────────────────────

  Widget _buildSetup(GoalShareController controller) {
    final busy = controller.busy;
    return ListView(
      key: const ValueKey('goal-share-list'),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Row(
                children: [
                  Icon(Icons.groups_rounded, size: 20, color: AppColors.teal),
                  SizedBox(width: 8),
                  Text(
                    '로그인 없이 함께 달려요',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                '이번 주 · 이번 달 목표를 정하고 방 코드(RUN-XXXX)를 친구와 나누면 '
                '서로의 달성률 · 누적 거리 · 최근 완주를 실시간으로 볼 수 있어요.\n'
                '내 러닝 기록은 이 기기의 SparkRun 활동 기록에서 자동으로 계산돼요.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          '내 프로필 · 목표',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('goal-share-nickname'),
          controller: _nickname,
          maxLength: 16,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
          decoration: _fieldDecoration(
            label: '닉네임',
            hint: '예: 러너-7KQ2 · 친구들이 보는 이름',
            icon: Icons.person_rounded,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('goal-share-weekly'),
                controller: _weekly,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                style:
                    const TextStyle(color: AppColors.textPrimary, fontSize: 15),
                decoration: _fieldDecoration(
                  label: '주간 목표',
                  hint: '20',
                  suffix: 'km',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const ValueKey('goal-share-monthly'),
                controller: _monthly,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                style:
                    const TextStyle(color: AppColors.textPrimary, fontSize: 15),
                decoration: _fieldDecoration(
                  label: '월간 목표',
                  hint: '80',
                  suffix: 'km',
                ),
              ),
            ),
          ],
        ),
        if (controller.error != null) ...[
          const SizedBox(height: 12),
          _messageBanner(controller.error!, error: true),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 50,
          child: FilledButton.icon(
            key: const ValueKey('goal-share-create'),
            onPressed: busy ? null : _onCreate,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: const Color(0xFF04141A),
              disabledBackgroundColor: AppColors.teal.withValues(alpha: 0.35),
              textStyle:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF04141A),
                    ),
                  )
                : const Icon(Icons.add_circle_outline_rounded, size: 20),
            label: const Text('새 방 만들기'),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: const [
            Expanded(child: Divider(color: AppColors.divider)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '또는 방 코드로 참여',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(child: Divider(color: AppColors.divider)),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('goal-share-code'),
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          maxLength: 10,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          ),
          decoration: _fieldDecoration(
            label: '방 코드',
            hint: 'RUN-AB12',
            icon: Icons.tag_rounded,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 50,
          child: OutlinedButton.icon(
            key: const ValueKey('goal-share-join'),
            onPressed: busy ? null : _onJoin,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.tealBright,
              side: const BorderSide(color: AppColors.teal, width: 1.4),
              textStyle:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.login_rounded, size: 20),
            label: const Text('방 코드로 참여하기'),
          ),
        ),
      ],
    );
  }

  // ───────────────────────── 방 화면 ─────────────────────────

  Widget _buildRoom(GoalShareController controller, GoalShareProfile profile) {
    final code = controller.roomCode ?? '';
    final me = controller.me;
    final friends = controller.friends;
    final now = controller.now;
    return ListView(
      key: const ValueKey('goal-share-list'),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
      children: [
        // 초대 코드 카드.
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '초대 코드',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      code,
                      key: const ValueKey('goal-share-room-code'),
                      style: const TextStyle(
                        color: AppColors.tealBright,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.0,
                        height: 1.15,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('goal-share-copy'),
                    tooltip: '방 코드 복사',
                    onPressed: _copyCode,
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    color: AppColors.textSecondary,
                  ),
                  IconButton(
                    key: const ValueKey('goal-share-share'),
                    tooltip: '초대 문구 공유',
                    onPressed: _shareInvite,
                    icon: const Icon(Icons.ios_share_rounded, size: 20),
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              Text(
                '친구가 이 코드를 입력하면 같은 방에서 목표 달성률을 함께 봐요.',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        if (controller.error != null) ...[
          const SizedBox(height: 10),
          _messageBanner(controller.error!, error: true),
        ],
        if (controller.notice != null) ...[
          const SizedBox(height: 10),
          _messageBanner(controller.notice!),
        ],
        const SizedBox(height: 14),
        // 내 현황 카드.
        _card(
          borderColor: AppColors.teal.withValues(alpha: 0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.nickname,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.teal.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '나',
                            style: TextStyle(
                              color: AppColors.tealBright,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('goal-share-edit-goals'),
                    onPressed: controller.busy ? null : _openGoalsDialog,
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('목표 수정'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.teal,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (me != null) ...[
                _progressRow(
                  label: '이번 주',
                  percentKey: const ValueKey('goal-share-my-weekly-percent'),
                  barKey: const ValueKey('goal-share-my-weekly-bar'),
                  member: me,
                  km: me.weeklyKm,
                  goalKm: me.weeklyGoalKm,
                  percent: me.weeklyPercent,
                  progress: me.weeklyProgress,
                  color: AppColors.teal,
                ),
                const SizedBox(height: 12),
                _progressRow(
                  label: '이번 달',
                  percentKey: const ValueKey('goal-share-my-monthly-percent'),
                  barKey: const ValueKey('goal-share-my-monthly-bar'),
                  member: me,
                  km: me.monthlyKm,
                  goalKm: me.monthlyGoalKm,
                  percent: me.monthlyPercent,
                  progress: me.monthlyProgress,
                  color: const Color(0xFFFFB74D),
                ),
                const SizedBox(height: 10),
                Text(
                  '이번 주 ${me.weeklyRunCount}회 · 이번 달 ${me.monthlyRunCount}회 '
                  '· 최근 ${GoalShareFormat.recentActivity(me.lastRunAt, now, km: me.lastRunKm)}',
                  key: const ValueKey('goal-share-my-summary'),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    controller.busy
                        ? '내 현황을 동기화하는 중...'
                        : '내 현황을 불러오는 중...',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '함께 달리는 친구 (${friends.length})',
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        if (friends.isEmpty)
          _card(
            child: const Row(
              children: [
                Icon(Icons.person_add_alt_rounded,
                    size: 20, color: AppColors.textMuted),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '아직 친구가 없어요. 위 초대 코드를 공유해 함께 달려 보세요!',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (final member in friends)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _memberCard(controller, member, now),
            ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            controller.lastSyncedAt == null
                ? '아직 동기화하지 않았어요.'
                : '마지막 동기화 ${GoalShareFormat.clock(controller.lastSyncedAt!)}'
                    '${widget.pollInterval == null ? '' : ' · ${widget.pollInterval!.inSeconds}초마다 자동 새로고침'}',
            key: const ValueKey('goal-share-synced-at'),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            key: const ValueKey('goal-share-leave'),
            onPressed: controller.busy ? null : _confirmLeave,
            icon: const Icon(Icons.logout_rounded, size: 16),
            label: const Text('방 나가기'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
              textStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _progressRow({
    required String label,
    required Key percentKey,
    required Key barKey,
    required GoalShareMember member,
    required double km,
    required double goalKm,
    required double percent,
    required double progress,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${km.toStringAsFixed(1)} / ${GoalShareFormat.goal(goalKm)} km',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              GoalShareFormat.percent(percent),
              key: percentKey,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            key: barKey,
            value: progress,
            minHeight: 8,
            color: color,
            backgroundColor: const Color(0xFF1A2431),
          ),
        ),
      ],
    );
  }

  Widget _memberCard(
    GoalShareController controller,
    GoalShareMember member,
    DateTime now,
  ) {
    final busy = controller.busy;
    return Container(
      key: ValueKey('goal-share-member-${member.memberId}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  member.nickname,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (member.weeklyGoalDone)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC857).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '🏅 주간 달성',
                      style: TextStyle(
                        color: Color(0xFFFFC857),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              _cheerButton(controller, member, busy),
            ],
          ),
          const SizedBox(height: 8),
          _miniProgress(
            key: ValueKey('goal-share-member-${member.memberId}-weekly'),
            label: '주',
            km: member.weeklyKm,
            goalKm: member.weeklyGoalKm,
            percent: member.weeklyPercent,
            progress: member.weeklyProgress,
            color: AppColors.teal,
          ),
          const SizedBox(height: 6),
          _miniProgress(
            key: ValueKey('goal-share-member-${member.memberId}-monthly'),
            label: '월',
            km: member.monthlyKm,
            goalKm: member.monthlyGoalKm,
            percent: member.monthlyPercent,
            progress: member.monthlyProgress,
            color: const Color(0xFFFFB74D),
          ),
          const SizedBox(height: 8),
          Text(
            '누적 월 ${member.monthlyKm.toStringAsFixed(1)} km · '
            '이번 달 ${member.monthlyRunCount}회 · '
            '${GoalShareFormat.recentActivity(member.lastRunAt, now, km: member.lastRunKm)}',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cheerButton(
    GoalShareController controller,
    GoalShareMember member,
    bool busy,
  ) {
    return Material(
      color: AppColors.teal.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: ValueKey('goal-share-cheer-${member.memberId}'),
        borderRadius: BorderRadius.circular(18),
        onTap: busy ? null : () => controller.cheerMember(member.memberId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('👏', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 4),
              Text(
                '응원 ${member.cheerCount}',
                key: ValueKey('goal-share-cheer-count-${member.memberId}'),
                style: const TextStyle(
                  color: AppColors.tealBright,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniProgress({
    required Key key,
    required String label,
    required double km,
    required double goalKm,
    required double percent,
    required double progress,
    required Color color,
  }) {
    return Row(
      key: key,
      children: [
        SizedBox(
          width: 16,
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              color: color,
              backgroundColor: const Color(0xFF1A2431),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 104,
          child: Text(
            '${km.toStringAsFixed(1)}/${GoalShareFormat.goal(goalKm)}km '
            '${GoalShareFormat.percent(percent)}',
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  // ───────────────────────── 공통 위젯 ─────────────────────────

  Widget _card({
    required Widget child,
    Color? borderColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? AppColors.cardBorder),
      ),
      child: child,
    );
  }

  Widget _messageBanner(String message, {bool error = false}) {
    final color = error ? AppColors.heart : AppColors.teal;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: error ? const Color(0xFFFF9AA6) : AppColors.tealBright,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
    IconData? icon,
    String? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
      prefixIcon:
          icon == null ? null : Icon(icon, size: 19, color: AppColors.textMuted),
      suffixText: suffix,
      suffixStyle: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
      counterStyle: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
      filled: true,
      fillColor: const Color(0xFF111923),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.teal, width: 1.4),
      ),
    );
  }
}

class _GoalsResult {
  final double weeklyGoalKm;
  final double monthlyGoalKm;

  const _GoalsResult({required this.weeklyGoalKm, required this.monthlyGoalKm});
}

class _GoalsDialog extends StatefulWidget {
  final double weeklyGoalKm;
  final double monthlyGoalKm;

  const _GoalsDialog({required this.weeklyGoalKm, required this.monthlyGoalKm});

  @override
  State<_GoalsDialog> createState() => _GoalsDialogState();
}

class _GoalsDialogState extends State<_GoalsDialog> {
  late final TextEditingController _weekly;
  late final TextEditingController _monthly;
  String? _error;

  @override
  void initState() {
    super.initState();
    _weekly = TextEditingController(text: GoalShareFormat.goal(widget.weeklyGoalKm));
    _monthly =
        TextEditingController(text: GoalShareFormat.goal(widget.monthlyGoalKm));
  }

  @override
  void dispose() {
    _weekly.dispose();
    _monthly.dispose();
    super.dispose();
  }

  void _submit() {
    final weekly = double.tryParse(_weekly.text.trim());
    final monthly = double.tryParse(_monthly.text.trim());
    if (weekly == null || weekly <= 0 || monthly == null || monthly <= 0) {
      setState(() => _error = '0보다 큰 목표(km)를 입력해 주세요.');
      return;
    }
    Navigator.of(context).pop(
      _GoalsResult(weeklyGoalKm: weekly, monthlyGoalKm: monthly),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.cardBorder),
      ),
      title: const Text(
        '내 목표 설정',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('goal-share-dialog-weekly'),
            controller: _weekly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
            decoration: const InputDecoration(
              labelText: '주간 목표 (km)',
              labelStyle: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
              suffixText: 'km',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('goal-share-dialog-monthly'),
            controller: _monthly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
            decoration: const InputDecoration(
              labelText: '월간 목표 (km)',
              labelStyle: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
              suffixText: 'km',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: Color(0xFFFF9AA6), fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            '취소',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
        FilledButton(
          key: const ValueKey('goal-share-dialog-save'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.teal,
            foregroundColor: const Color(0xFF04141A),
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          onPressed: _submit,
          child: const Text('저장'),
        ),
      ],
    );
  }
}
