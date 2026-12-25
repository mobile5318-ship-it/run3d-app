import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

/// 실시간 러닝 화면 최상단 헤더 (v1.7.0).
///
/// 기존 헤더의 `자동 일시정지 · 움직이면 자동 재개` 같은 상단 상태 멘트를 없애고,
/// 오른쪽에 누르기 쉬운 알약형 `✕ 나가기` 버튼을 둔다.
/// (실내 테스트처럼 GPS 움직임이 없어 완주할 수 없을 때도 쉽게 종료할 수 있게 한다.)
class LiveRunHeader extends StatelessWidget {
  /// 현재 달리는 중인지 (LIVE 점 색상).
  final bool running;

  /// 로딩 중이면 작은 스피너를 보여 준다.
  final bool loading;

  /// `✕ 나가기` 버튼을 눌렀을 때. null 이면 비활성화.
  final VoidCallback? onExit;

  const LiveRunHeader({
    super.key,
    required this.running,
    this.loading = false,
    this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onExit != null;
    return SizedBox(
      height: 42,
      child: Row(
        children: [
          Semantics(
            label: '● LIVE',
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: running ? AppColors.heart : AppColors.textMuted,
                shape: BoxShape.circle,
                boxShadow: running
                    ? [
                        BoxShadow(
                          color: AppColors.heart.withValues(alpha: 0.7),
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 7),
          const Text(
            'LIVE · 실시간 러닝',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const Spacer(),
          if (loading)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: AppColors.teal,
                ),
              ),
            ),
          Semantics(
            button: true,
            enabled: enabled,
            label: '나가기, 기록을 저장하지 않고 종료',
            child: Material(
              color: AppColors.heart.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                key: const ValueKey('live-exit-button'),
                borderRadius: BorderRadius.circular(22),
                onTap: onExit,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: enabled
                          ? AppColors.heart.withValues(alpha: 0.8)
                          : AppColors.textMuted.withValues(alpha: 0.4),
                      width: 1.4,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: enabled ? AppColors.heart : AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '나가기',
                        style: TextStyle(
                          color: enabled ? AppColors.heart : AppColors.textMuted,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
