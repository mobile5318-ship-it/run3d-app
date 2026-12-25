import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../services/run_coach.dart';
import '../services/start_countdown.dart';

/// START 를 누른 뒤 3D 지도 화면 위를 덮는 전체 화면 카운트다운.
///
/// 화면 중앙에 큰 숫자(3 → 2 → 1)가 튀어오르듯 바뀌고, 마지막에는
/// "달리기를 시작합니다" 문구를 보여 준다. 오버레이 뒤에서는 3D 지도가
/// 미리 로딩되어 카운트다운이 끝나면 바로 실시간 러닝 화면으로 전환된다.
class CountdownOverlay extends StatelessWidget {
  /// 현재 카운트다운 단계. null 이면 아무것도 그리지 않는다.
  final CountdownStep? step;

  /// 목표 코칭이 켜져 있으면 상단에 목표 요약을 보여 준다.
  final RunGoal? goal;

  const CountdownOverlay({super.key, required this.step, this.goal});

  @override
  Widget build(BuildContext context) {
    final current = step;
    if (current == null) return const SizedBox.shrink();
    return ColoredBox(
      color: AppColors.background,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.15),
            radius: 0.95,
            colors: [Color(0xFF10202A), AppColors.background],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 28),
              if (goal != null)
                Text(
                  '목표 ${goal!.kmLabel} · ${goal!.minutesLabel}',
                  key: const ValueKey('countdown-goal'),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, animation) {
                      return ScaleTransition(
                        scale: Tween<double>(begin: 0.55, end: 1.0)
                            .animate(animation),
                        child: FadeTransition(opacity: animation, child: child),
                      );
                    },
                    child: current.isGo
                        ? Text(
                            current.label,
                            key: ValueKey('countdown-go:$titleKey(current)'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.tealBright,
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              height: 1.25,
                              letterSpacing: -0.3,
                            ),
                          )
                        : Text(
                            current.label,
                            key: ValueKey('countdown-num:${current.label}'),
                            style: const TextStyle(
                              color: AppColors.teal,
                              fontSize: 168,
                              fontWeight: FontWeight.w900,
                              height: 1.0,
                              letterSpacing: -4,
                              shadows: [
                                Shadow(
                                  color: Color(0x882EE6C5),
                                  blurRadius: 40,
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 46),
                child: Text(
                  current.isGo ? '카운트다운이 끝나면 바로 달리기를 시작합니다' : '곧 달리기를 시작합니다',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 같은 문구가 반복돼도 AnimatedSwitcher 가 새 단계로 인식하도록 키를 만든다.
  String titleKey(CountdownStep step) => step.label;
}
