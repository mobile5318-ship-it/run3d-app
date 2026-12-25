import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_data.dart';
import '../services/gps_status.dart';
import '../services/run_coach.dart';
import '../services/tts_service.dart';
import 'map_3d_view.dart';

/// 앱 첫 진입 · 실시간 러닝 시작 화면 (나이키 런 스타일 · v1.5.0).
///
/// - 상단에 현재 위치 지도(미리보기). 현재 위치 마커는 GPS 수신 전에는
///   주황/회색, GPS가 잡히면 녹색으로 바뀐다. `"GPS 연결됨"` 같은 문구 카드는 없앴다.
/// - 러닝 모드 두 가지를 버튼으로 선택: ① 목표 설정 모드(거리·시간) ② 목표 없이 바로 시작(자유 러닝)
/// - 음성 안내는 항상 켜져 있다. (ON/OFF 토글 · 테스트 버튼 없음, TTS 상태 배지와 진단만 유지)
/// - 큰 `START` 버튼 → 카운트다운으로 이어짐
class LiveStartScreen extends StatelessWidget {
  final RunGoal goal;

  /// true: 목표 설정 모드, false: 자유 러닝(목표 없이 바로 시작).
  final bool goalMode;
  final GpsStatus gpsStatus;
  final TtsStatus ttsStatus;
  final bool busy;

  /// 시작 화면 지도 (미리보기 모드). 테스트에서는 생략할 수 있다.
  final Widget? map;

  final ValueChanged<RunGoal> onGoalChanged;
  final ValueChanged<bool> onGoalModeChanged;
  final VoidCallback onGpsTap;
  final VoidCallback onStart;
  final VoidCallback onPickGpx;
  final VoidCallback onHealthConnect;
  final VoidCallback onLoadSample;

  const LiveStartScreen({
    super.key,
    required this.goal,
    required this.goalMode,
    required this.gpsStatus,
    required this.ttsStatus,
    required this.busy,
    required this.onGoalChanged,
    required this.onGoalModeChanged,
    required this.onGpsTap,
    required this.onStart,
    required this.onPickGpx,
    required this.onHealthConnect,
    required this.onLoadSample,
    this.map,
  });

  /// 지도 마커 상태: 위치 권한/서비스가 없으면 회색, 수신 전 주황, 수신 후 녹색.
  PreviewMarkerState get markerState {
    if (gpsStatus.checking || !gpsStatus.ready) return PreviewMarkerState.off;
    return gpsStatus.hasFix
        ? PreviewMarkerState.fixed
        : PreviewMarkerState.searching;
  }

  /// 스크린리더용 마커 상태 설명.
  String get markerSemanticLabel => switch (markerState) {
        PreviewMarkerState.fixed => '현재 위치 마커: GPS 수신 완료, 녹색',
        PreviewMarkerState.searching => '현재 위치 마커: GPS 수신 중, 주황색',
        PreviewMarkerState.off => '현재 위치 마커: 위치 꺼짐, 회색',
      };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(),
          const SizedBox(height: 12),
          _buildMapCard(),
          const SizedBox(height: 14),
          _buildModeSection(),
          const SizedBox(height: 10),
          if (goalMode) _buildGoalSection() else _buildFreeRunInfo(),
          const SizedBox(height: 10),
          _buildVoiceCard(),
          const SizedBox(height: 18),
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

  Widget _buildMapCard() {
    final showHint = !gpsStatus.checking && !gpsStatus.ready;
    final hintText = gpsStatus.actionHint ?? gpsStatus.label;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: markerSemanticLabel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 232,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: AppColors.mapBackground,
                child: map ??
                    const Center(
                      child: Icon(
                        Icons.map_rounded,
                        size: 42,
                        color: AppColors.textMuted,
                      ),
                    ),
              ),
              // 지도 위 어두운 그라데이션 (하단 안내 칩 가독성)
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0x66000000)],
                      stops: [0.6, 1.0],
                    ),
                  ),
                ),
              ),
              if (gpsStatus.checking)
                const Positioned(
                  left: 12,
                  bottom: 12,
                  child: _MapChip(
                    key: ValueKey('gps-map-checking'),
                    icon: Icons.gps_not_fixed_rounded,
                    label: 'GPS 확인 중...',
                    color: AppColors.textSecondary,
                    showSpinner: true,
                  ),
                )
              else if (showHint)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('gps-map-hint'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: onGpsTap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xE6111923),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.heart.withValues(alpha: 0.7),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.location_off_rounded,
                                  size: 16, color: AppColors.heart),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  hintText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded,
                                  size: 16, color: AppColors.textSecondary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '러닝 모드',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _ModeButton(
                key: const ValueKey('mode-goal'),
                icon: Icons.flag_rounded,
                title: '목표 설정',
                subtitle: '거리 · 시간 목표 코칭',
                selected: goalMode,
                semanticLabel: '목표 설정 모드',
                onTap: () => onGoalModeChanged(true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ModeButton(
                key: const ValueKey('mode-free'),
                icon: Icons.directions_run_rounded,
                title: '자유 러닝',
                subtitle: '목표 없이 바로 시작',
                selected: !goalMode,
                semanticLabel: '목표 없이 바로 시작하는 자유 러닝 모드',
                onTap: () => onGoalModeChanged(false),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGoalSection() {
    final paceText =
        '목표 페이스 ${RunData.formatPace(goal.targetPaceSecondsPerKm)} /km';
    return Container(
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
                  enabled: true,
                  minusKey: const ValueKey('goal-km-minus'),
                  plusKey: const ValueKey('goal-km-plus'),
                  minusSemantic: '목표 거리 줄이기',
                  plusSemantic: '목표 거리 늘리기',
                  onMinus: () =>
                      onGoalChanged(goal.adjustedKm(-RunGoal.kmStep)),
                  onPlus: () => onGoalChanged(goal.adjustedKm(RunGoal.kmStep)),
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
                  value: goal.targetMinutes == goal.targetMinutes.roundToDouble()
                      ? goal.targetMinutes.round().toString()
                      : goal.targetMinutes.toStringAsFixed(1),
                  unit: '분',
                  enabled: true,
                  minusKey: const ValueKey('goal-minutes-minus'),
                  plusKey: const ValueKey('goal-minutes-plus'),
                  minusSemantic: '목표 시간 줄이기',
                  plusSemantic: '목표 시간 늘리기',
                  onMinus: () =>
                      onGoalChanged(goal.adjustedMinutes(-RunGoal.minuteStep)),
                  onPlus: () =>
                      onGoalChanged(goal.adjustedMinutes(RunGoal.minuteStep)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            paceText,
            style: const TextStyle(
              color: AppColors.teal,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFreeRunInfo() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: const Row(
        children: [
          Icon(Icons.bolt_rounded, size: 18, color: AppColors.teal),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '목표 없이 바로 달려요. 1km마다 이번 구간 페이스를 음성으로 알려드려요.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
        ],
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
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.record_voice_over_rounded,
                  size: 18, color: AppColors.teal),
              SizedBox(width: 8),
              Text(
                '음성 안내',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Spacer(),
              Text(
                '항상 켜짐',
                style: TextStyle(
                  color: AppColors.teal,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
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
      label: goalMode ? '스타트, 목표 설정 모드' : '스타트, 자유 러닝',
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
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.play_arrow_rounded,
                          size: 26, color: Color(0xFF04141A)),
                      const SizedBox(width: 6),
                      Text(
                        goalMode ? 'START' : '바로 시작',
                        style: const TextStyle(
                          color: Color(0xFF04141A),
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.0,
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

class _MapChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool showSpinner;

  const _MapChip({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.showSpinner = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xE6111923),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSpinner)
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: AppColors.teal,
              ),
            )
          else
            Icon(icon, size: 16, color: color),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// 러닝 모드 선택 버튼 (목표 설정 vs 자유 러닝).
class _ModeButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;

  const _ModeButton({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: Material(
        color: selected
            ? AppColors.teal.withValues(alpha: 0.16)
            : const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? AppColors.teal
                    : Colors.white.withValues(alpha: 0.12),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? AppColors.tealBright : AppColors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: selected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected
                              ? AppColors.textSecondary
                              : AppColors.textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(Icons.check_circle_rounded,
                      size: 17, color: AppColors.teal),
              ],
            ),
          ),
        ),
      ),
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
