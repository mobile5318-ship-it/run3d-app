import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

/// 좌측 상단 `≡` 버튼으로 여는 햄버거 메뉴 (v1.6.0 · v1.9.0 개편).
///
/// 홈(러닝 시작) · 활동 · 챌린지 · 함께 달리기(목표 공유) · GPX 불러오기 ·
/// 헬스 커넥트 · 샘플 보기 · 갤럭시 워치 연동을 담는다.
/// v1.9.0: `음성 안내 상태` 타일은 숨겼다. (TTS 음성 코치는 그대로 동작한다)
class AppMenuDrawer extends StatelessWidget {
  final VoidCallback onHome;
  final VoidCallback onActivity;
  final VoidCallback onChallenges;
  final VoidCallback onGoalShare;
  final VoidCallback onPickGpx;
  final VoidCallback onHealthConnect;
  final VoidCallback onLoadSample;
  final VoidCallback onWearWatch;

  /// 메뉴 상단에 표시하는 버전 문구.
  final String versionLabel;

  const AppMenuDrawer({
    super.key,
    required this.onHome,
    required this.onActivity,
    required this.onChallenges,
    required this.onGoalShare,
    required this.onPickGpx,
    required this.onHealthConnect,
    required this.onLoadSample,
    required this.onWearWatch,
    this.versionLabel = 'v1.9.0',
  });

  @override
  Widget build(BuildContext context) {
    return Drawer(
      key: const ValueKey('app-menu-drawer'),
      backgroundColor: AppColors.card,
      width: 308,
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Row(
                children: [
                  // v1.8.0: SparkRun 로고 (Speed Flame 아이콘).
                  ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(
                      'assets/sparkrun_logo.png',
                      width: 38,
                      height: 38,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SparkRun',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 19,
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
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    versionLabel,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: AppColors.divider, height: 1),
            _sectionLabel('러닝'),
            _DrawerTile(
              key: const ValueKey('drawer-home'),
              icon: Icons.directions_run_rounded,
              title: '러닝 시작',
              subtitle: '홈 · 지도 · START',
              onTap: onHome,
            ),
            _DrawerTile(
              key: const ValueKey('drawer-activity'),
              icon: Icons.bar_chart_rounded,
              title: '활동',
              subtitle: '누적 기록 · 주/월/년/전체',
              onTap: onActivity,
            ),
            _DrawerTile(
              key: const ValueKey('drawer-challenges'),
              icon: Icons.emoji_events_rounded,
              title: '챌린지',
              subtitle: '챌린지 진행률 · 스탬프함',
              onTap: onChallenges,
            ),
            _DrawerTile(
              key: const ValueKey('drawer-goal-share'),
              icon: Icons.groups_rounded,
              title: '함께 달리기',
              subtitle: '목표 공유 · 방 코드로 친구와 실시간',
              onTap: onGoalShare,
            ),
            _DrawerTile(
              key: const ValueKey('drawer-wear'),
              icon: Icons.watch_rounded,
              title: '갤럭시 워치 연동',
              subtitle: '워치 연결 · 실시간 동기화',
              onTap: onWearWatch,
            ),
            _sectionLabel('기록 가져오기'),
            _DrawerTile(
              key: const ValueKey('drawer-gpx'),
              icon: Icons.folder_open_rounded,
              title: 'GPX 불러오기',
              subtitle: '기기의 GPX 파일 열기',
              onTap: onPickGpx,
            ),
            _DrawerTile(
              key: const ValueKey('drawer-health'),
              icon: Icons.health_and_safety_rounded,
              title: '헬스 커넥트',
              subtitle: '삼성 헬스 · NRC 운동 기록',
              onTap: onHealthConnect,
            ),
            _DrawerTile(
              key: const ValueKey('drawer-sample'),
              icon: Icons.map_rounded,
              title: '샘플 보기',
              subtitle: '3D 지도 예시 러닝',
              onTap: onLoadSample,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _DrawerTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppColors.teal.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: AppColors.teal),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded,
          size: 18, color: AppColors.textMuted),
      onTap: () {
        Navigator.of(context).pop();
        onTap();
      },
    );
  }
}
