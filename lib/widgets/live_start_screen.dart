import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_data.dart';
import '../services/gps_status.dart';
import '../services/run_coach.dart';
import '../services/tts_service.dart';

/// 앱 첫 진입 · 실시간 러닝 시작 화면 (나이키 런 스타일).
///
/// - 오늘의 목표 거리(km) · 목표 시간(분)을 큰 스테퍼로 설정 (목표 끄기/켜기 포함)
/// - 현재 GPS 수신 상태 (`GPS 수신 중...` → `GPS 연결됨 (정확도 Xm)`)
/// - TTS 엔진 상태 배지 + 음성 테스트
/// - 큰 `START` 버튼 → 카운트다운으로 이어짐
class LiveStartScreen extends StatelessWidget {
  final RunGoal goal;
  final bool goalEnabled;
  final bool voiceEnabled;
  final GpsStatus gpsStatus;
  final TtsStatus ttsStatus;
  final bool ttsBusy;
  final bool busy;

  final ValueChanged<RunGoal> onGoalChanged;
  final ValueChanged<bool> onGoalEnabledChanged;
  final ValueChanged<bool> onVoiceEnabledChanged;
  final VoidCallback onTestVoice;
  final VoidCallback onGpsTap;
  final VoidCallback onStart;
  final VoidCallback onPickGpx;
  final VoidCallback onHealthConnect;
  final VoidCallback onLoadSample;

  const LiveStartScreen({
    super.key,
    required this.goal,
    required this.goalEnabled,
    required this.voiceEnabled,
    required this.gpsStatus,
    required this.ttsStatus,
    required this.ttsBusy,
    required this.busy,
    required this.onGoalChanged,
    required this.onGoalEnabledChanged,
    required this.onVoiceEnabledChanged,
    required this.onTestVoice,
    required this.onGpsTap,
    required this.onStart,
    required this.onPickGpx,
    required this.onHealthConnect,
    required this.onLoadSample,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          _buildGoalSection(),
          const SizedBox(height: 12),
          _buildGpsCard(),
          const SizedBox(height: 10),
          _buildVoiceCard(),
          const SizedBox(height: 20),
          _buildStartButton(),
          const SizedBox(height: 10),
          _buildSecondaryRow(),
          const SizedBox(height: 8),
          const Text(
            '화면이 꺼져도 1km마다 음성으로 페이스를 알려 주고, 시작할 때 현재 날씨를 안내해요.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 10.5,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 4,
          height: 22,
          decoration: BoxDecoration(
            color: AppColors.teal,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 9),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Run3D',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.3,
                  height: 1.1,
                ),
              ),
              SizedBox(height: 2),
              Text(
                '실시간 러닝 · 3D 트래킹',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGoalSection() {
    final paceText = goalEnabled
        ? '목표 페이스 ${RunData.formatPace(goal.targetPaceSecondsPerKm)} /km'
        : '목표 꺼짐 · 자유롭게 달리기';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text(
              '오늘의 러닝',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            _MiniToggle(
              key: const ValueKey('goal-toggle'),
              label: goalEnabled ? '목표 코칭 ON' : '목표 코칭 OFF',
              active: goalEnabled,
              semanticLabel: goalEnabled ? '목표 코칭 끄기' : '목표 코칭 켜기',
              onTap: () => onGoalEnabledChanged(!goalEnabled),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF141D29), Color(0xFF0B1119)],
            ),
            border: Border.all(color: AppColors.cardBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x55000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _GoalDial(
                      key: const ValueKey('goal-km'),
                      label: '목표 거리',
                      value: goal.targetKm.toStringAsFixed(1),
                      unit: 'km',
                      enabled: goalEnabled,
                      minusKey: const ValueKey('goal-km-minus'),
                      plusKey: const ValueKey('goal-km-plus'),
                      minusSemantic: '목표 거리 줄이기',
                      plusSemantic: '목표 거리 늘리기',
                      onMinus: () =>
                          onGoalChanged(goal.adjustedKm(-RunGoal.kmStep)),
                      onPlus: () =>
                          onGoalChanged(goal.adjustedKm(RunGoal.kmStep)),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 64,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    color: AppColors.divider,
                  ),
                  Expanded(
                    child: _GoalDial(
                      key: const ValueKey('goal-minutes'),
                      label: '목표 시간',
                      value: goal.targetMinutes ==
                              goal.targetMinutes.roundToDouble()
                          ? goal.targetMinutes.round().toString()
                          : goal.targetMinutes.toStringAsFixed(1),
                      unit: '분',
                      enabled: goalEnabled,
                      minusKey: const ValueKey('goal-minutes-minus'),
                      plusKey: const ValueKey('goal-minutes-plus'),
                      minusSemantic: '목표 시간 줄이기',
                      plusSemantic: '목표 시간 늘리기',
                      onMinus: () => onGoalChanged(
                          goal.adjustedMinutes(-RunGoal.minuteStep)),
                      onPlus: () => onGoalChanged(
                          goal.adjustedMinutes(RunGoal.minuteStep)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                paceText,
                style: TextStyle(
                  color: goalEnabled ? AppColors.teal : AppColors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGpsCard() {
    final Color color;
    final IconData icon;
    if (!gpsStatus.checking && gpsStatus.ready) {
      if (gpsStatus.quality == GpsFixQuality.good) {
        color = AppColors.teal;
        icon = Icons.gps_fixed_rounded;
      } else if (gpsStatus.quality == GpsFixQuality.weak) {
        color = const Color(0xFFFFC857);
        icon = Icons.gps_not_fixed_rounded;
      } else {
        color = const Color(0xFFFFC857);
        icon = Icons.gps_not_fixed_rounded;
      }
    } else if (gpsStatus.checking) {
      color = AppColors.textSecondary;
      icon = Icons.gps_not_fixed_rounded;
    } else {
      color = AppColors.heart;
      icon = Icons.location_off_rounded;
    }
    final hint = gpsStatus.actionHint;
    return Semantics(
      button: true,
      label: 'GPS 상태: ${gpsStatus.label}',
      child: Material(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const ValueKey('gps-status-card'),
          borderRadius: BorderRadius.circular(14),
          onTap: onGpsTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gpsStatus.label,
                        style: TextStyle(
                          color: color,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      if (hint != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          hint,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (gpsStatus.checking)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: AppColors.teal,
                    ),
                  )
                else
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVoiceCard() {
    final ready = ttsStatus.ready;
    final failed = !ready &&
        ttsStatus.state != null &&
        ttsStatus.state != 'NONE' &&
        ttsStatus.state != 'INITIALIZING';
    final badgeColor = failed
        ? AppColors.heart
        : ready
            ? AppColors.teal
            : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      decoration: BoxDecoration(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.record_voice_over_rounded,
                  size: 18, color: AppColors.teal),
              const SizedBox(width: 8),
              const Text(
                '음성 안내',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              _MiniToggle(
                key: const ValueKey('voice-toggle'),
                label: voiceEnabled ? '음성 ON' : '음성 OFF',
                active: voiceEnabled,
                semanticLabel: voiceEnabled ? '음성 안내 끄기' : '음성 안내 켜기',
                onTap: () => onVoiceEnabledChanged(!voiceEnabled),
              ),
              const SizedBox(width: 6),
              _MiniToggle(
                key: const ValueKey('voice-test-button'),
                label: ttsBusy ? '확인 중' : '테스트',
                active: false,
                accent: true,
                semanticLabel: '음성 테스트',
                onTap: ttsBusy ? null : onTestVoice,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3, left: 2),
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  ttsStatus.badgeText,
                  key: const ValueKey('tts-badge-text'),
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStartButton() {
    return Semantics(
      button: true,
      enabled: !busy,
      label: '스타트',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('start-button'),
          borderRadius: BorderRadius.circular(36),
          onTap: busy ? null : onStart,
          child: Container(
            height: 68,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(36),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: busy
                    ? [
                        AppColors.teal.withValues(alpha: 0.35),
                        AppColors.teal.withValues(alpha: 0.25),
                      ]
                    : [AppColors.tealBright, AppColors.teal],
              ),
              boxShadow: busy
                  ? null
                  : [
                      BoxShadow(
                        color: AppColors.teal.withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Color(0xFF04141A),
                    ),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.play_arrow_rounded,
                          size: 26, color: Color(0xFF04141A)),
                      SizedBox(width: 6),
                      Text(
                        'START',
                        style: TextStyle(
                          color: Color(0xFF04141A),
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.4,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryRow() {
    return Row(
      children: [
        Expanded(
          child: _SecondaryButton(
            key: const ValueKey('open-gpx-button'),
            icon: Icons.folder_open_rounded,
            label: 'GPX 불러오기',
            onTap: busy ? null : onPickGpx,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _SecondaryButton(
            key: const ValueKey('open-health-button'),
            icon: Icons.health_and_safety_rounded,
            label: '헬스 커넥트',
            onTap: busy ? null : onHealthConnect,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _SecondaryButton(
            key: const ValueKey('open-sample-button'),
            icon: Icons.directions_run_rounded,
            label: '샘플 보기',
            onTap: busy ? null : onLoadSample,
          ),
        ),
      ],
    );
  }
}

/// 목표 거리 · 시간을 크게 보여 주는 스테퍼.
class _GoalDial extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final bool enabled;
  final Key minusKey;
  final Key plusKey;
  final String minusSemantic;
  final String plusSemantic;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  const _GoalDial({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.enabled,
    required this.minusKey,
    required this.plusKey,
    required this.minusSemantic,
    required this.plusSemantic,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    final valueColor = enabled ? AppColors.textPrimary : AppColors.textMuted;
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _DialButton(
              key: minusKey,
              icon: Icons.remove_rounded,
              semanticLabel: minusSemantic,
              onTap: enabled ? onMinus : null,
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        color: valueColor,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      unit,
                      style: TextStyle(
                        color: enabled
                            ? AppColors.textSecondary
                            : AppColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _DialButton(
              key: plusKey,
              icon: Icons.add_rounded,
              semanticLabel: plusSemantic,
              onTap: enabled ? onPlus : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _DialButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;

  const _DialButton({
    super.key,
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
      child: Material(
        color: enabled
            ? AppColors.teal.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.04),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(
              icon,
              size: 21,
              color: enabled ? AppColors.teal : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniToggle extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final bool active;
  final bool accent;
  final VoidCallback? onTap;

  const _MiniToggle({
    super.key,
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
    final enabled = onTap != null;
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
      enabled: enabled,
      selected: active,
      label: semanticLabel,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: border),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: enabled ? foreground : AppColors.textMuted,
                fontSize: 11,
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

class _SecondaryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _SecondaryButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color:
                        enabled ? AppColors.textSecondary : AppColors.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      color:
                          enabled ? AppColors.textPrimary : AppColors.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
