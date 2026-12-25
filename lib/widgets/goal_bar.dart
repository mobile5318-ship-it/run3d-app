import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../services/run_coach.dart';

/// 실시간 러닝 화면의 목표 거리·시간 설정 + 음성 안내 바.
///
/// 1행: 목표 거리(km) · 목표 시간(분) 스테퍼 (±)
/// 2행: 상태 문구 + [목표] · [음성] 토글 + [테스트] 버튼
class GoalBar extends StatelessWidget {
  final RunGoal goal;
  final bool goalEnabled;
  final bool voiceEnabled;

  /// 시작 전(ready)에만 거리·시간을 조절할 수 있다.
  final bool editable;
  final String statusText;
  final ValueChanged<RunGoal> onGoalChanged;
  final ValueChanged<bool> onGoalEnabledChanged;
  final ValueChanged<bool> onVoiceEnabledChanged;
  final VoidCallback onTestVoice;

  const GoalBar({
    super.key,
    required this.goal,
    required this.goalEnabled,
    required this.voiceEnabled,
    required this.editable,
    required this.statusText,
    required this.onGoalChanged,
    required this.onGoalEnabledChanged,
    required this.onVoiceEnabledChanged,
    required this.onTestVoice,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
      decoration: BoxDecoration(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: _GoalStepper(
                  label: '목표 거리',
                  value: goal.kmLabel,
                  minusSemantic: '목표 거리 줄이기',
                  plusSemantic: '목표 거리 늘리기',
                  onMinus: editable
                      ? () => onGoalChanged(goal.adjustedKm(-RunGoal.kmStep))
                      : null,
                  onPlus: editable
                      ? () => onGoalChanged(goal.adjustedKm(RunGoal.kmStep))
                      : null,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _GoalStepper(
                  label: '목표 시간',
                  value: goal.minutesLabel,
                  minusSemantic: '목표 시간 줄이기',
                  plusSemantic: '목표 시간 늘리기',
                  onMinus: editable
                      ? () => onGoalChanged(
                          goal.adjustedMinutes(-RunGoal.minuteStep))
                      : null,
                  onPlus: editable
                      ? () => onGoalChanged(
                          goal.adjustedMinutes(RunGoal.minuteStep))
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _MiniChip(
                label: '목표',
                semanticLabel: goalEnabled ? '목표 코칭 끄기' : '목표 코칭 켜기',
                active: goalEnabled,
                onTap: () => onGoalEnabledChanged(!goalEnabled),
              ),
              const SizedBox(width: 4),
              _MiniChip(
                label: '음성',
                semanticLabel: voiceEnabled ? '음성 안내 끄기' : '음성 안내 켜기',
                active: voiceEnabled,
                onTap: () => onVoiceEnabledChanged(!voiceEnabled),
              ),
              const SizedBox(width: 4),
              _MiniChip(
                label: '테스트',
                semanticLabel: '음성 테스트',
                active: false,
                accent: true,
                onTap: onTestVoice,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GoalStepper extends StatelessWidget {
  final String label;
  final String value;
  final String minusSemantic;
  final String plusSemantic;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _GoalStepper({
    required this.label,
    required this.value,
    required this.minusSemantic,
    required this.plusSemantic,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onMinus != null || onPlus != null;
    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: const Color(0xFF0D131B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          _StepButton(
            icon: Icons.remove_rounded,
            semanticLabel: minusSemantic,
            onTap: onMinus,
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      color:
                          enabled ? AppColors.textPrimary : AppColors.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _StepButton(
            icon: Icons.add_rounded,
            semanticLabel: plusSemantic,
            onTap: onPlus,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;

  const _StepButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            icon,
            size: 19,
            color: enabled ? AppColors.teal : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final bool active;
  final bool accent;
  final VoidCallback onTap;

  const _MiniChip({
    required this.label,
    required this.semanticLabel,
    required this.active,
    required this.onTap,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color background;
    final Color foreground;
    final Color border;
    if (active) {
      background = AppColors.teal.withValues(alpha: 0.22);
      foreground = AppColors.tealBright;
      border = AppColors.teal;
    } else if (accent) {
      background = AppColors.teal.withValues(alpha: 0.10);
      foreground = AppColors.teal;
      border = AppColors.teal.withValues(alpha: 0.5);
    } else {
      background = Colors.transparent;
      foreground = AppColors.textMuted;
      border = Colors.white.withValues(alpha: 0.14);
    }
    return Semantics(
      button: true,
      selected: active,
      label: semanticLabel,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
