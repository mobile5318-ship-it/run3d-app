import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_challenge.dart';
import 'stamp_badge.dart';

/// 챌린지 목표 달성 시 게임 퀘스트 보상처럼 보여 주는 "스탬프 획득!" 축하 연출.
class StampEarnedDialog extends StatefulWidget {
  final List<RunStamp> stamps;

  const StampEarnedDialog({super.key, required this.stamps});

  @override
  State<StampEarnedDialog> createState() => _StampEarnedDialogState();
}

class _StampEarnedDialogState extends State<StampEarnedDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const ValueKey('stamp-earned-dialog'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF14242A), Color(0xFF0A1218)],
          ),
          border: Border.all(
            color: AppColors.teal.withValues(alpha: 0.7),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.teal.withValues(alpha: 0.28),
              blurRadius: 30,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🎉', style: TextStyle(fontSize: 30)),
            const SizedBox(height: 4),
            const Text(
              '스탬프 획득!',
              style: TextStyle(
                color: AppColors.tealBright,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '챌린지 목표를 달성했어요',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 18),
            for (final stamp in widget.stamps) _buildStampRow(stamp),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('stamp-earned-ok'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  foregroundColor: const Color(0xFF04141A),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('좋아요!'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStampRow(RunStamp stamp) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.elasticOut.transform(_controller.value.clamp(0.0, 1.0));
        return Transform.scale(scale: 0.4 + 0.6 * t, child: child);
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StampBadge(label: stamp.badge, size: 64),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    stamp.title,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    '스탬프함에 보관했어요',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 스탬프 획득 축하 다이얼로그를 띄운다.
Future<void> showStampEarnedDialog(
  BuildContext context,
  List<RunStamp> stamps,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => StampEarnedDialog(stamps: stamps),
  );
}
