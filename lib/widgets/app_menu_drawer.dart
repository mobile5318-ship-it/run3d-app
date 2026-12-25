import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../services/tts_service.dart';

/// 좌측 상단 `≡` 버튼으로 여는 햄버거 메뉴 (v1.6.0).
///
/// 홈(러닝 시작) · 활동 · 챌린지 · GPX 불러오기 · 헬스 커넥트 · 샘플 보기 ·
/// 음성 안내 상태를 담는다.
class AppMenuDrawer extends StatelessWidget {
  final TtsStatus ttsStatus;
  final VoidCallback onHome;
  final VoidCallback onActivity;
  final VoidCallback onChallenges;
  final VoidCallback onPickGpx;
  final VoidCallback onHealthConnect;
  final VoidCallback onLoadSample;
  final VoidCallback onVoiceStatus;

  /// 메뉴 상단에 표시하는 버전 문구.
  final String versionLabel;

  const AppMenuDrawer({
    super.key,
    required this.ttsStatus,
    required this.onHome,
    required this.onActivity,
    required this.onChallenges,
    required this.onPickGpx,
    required this.onHealthConnect,
    required this.onLoadSample,
    required this.onVoiceStatus,
    this.versionLabel = 'v1.6.0',
  });

  @override
  Widget build(BuildContext context) {
    final voiceText = ttsStatus.voice?.trim();
    final voiceSummary = (voiceText != null && voiceText.isNotEmpty)
        ? '보이스 $voiceText · ${ttsStatus.badgeText}'
        : ttsStatus.badgeText;
    final ready = ttsStatus.ready;
    final failed = !ready &&
        ttsStatus.state != null &&
        ttsStatus.state != 'NONE' &&
        ttsStatus.state != 'INITIALIZING';
    final dotColor = failed
        ? AppColors.heart
        : ready
            ? AppColors.teal
            : AppColors.textSecondary;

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
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.directions_run_rounded,
                        color: AppColors.teal, size: 22),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Run3D',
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
            _sectionLabel('음성 안내'),
            _DrawerTile(
              key: const ValueKey('drawer-voice'),
              icon: Icons.record_voice_over_rounded,
              title: '음성 안내 상태',
              subtitle: voiceSummary,
              subtitleMaxLines: 3,
              trailingDot: dotColor,
              onTap: onVoiceStatus,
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
  final Color? trailingDot;
  final int subtitleMaxLines;

  const _DrawerTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingDot,
    this.subtitleMaxLines = 1,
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
        maxLines: subtitleMaxLines,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
      ),
      trailing: trailingDot == null
          ? const Icon(Icons.chevron_right_rounded,
              size: 18, color: AppColors.textMuted)
          : Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: trailingDot,
                shape: BoxShape.circle,
              ),
            ),
      onTap: () {
        Navigator.of(context).pop();
        onTap();
      },
    );
  }
}
