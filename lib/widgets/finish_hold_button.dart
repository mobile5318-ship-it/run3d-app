import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';

/// `완주·저장` 버튼 — 실수로 눌려 운동이 끝나지 않도록 **3초 이상 길게 눌러야**
/// 완전 종료되는 버튼 (v1.7.0).
///
/// 누르고 있는 동안 원형 진행 링([CircularProgressIndicator])이 차오르고,
/// 3초를 채우면 [onCompleted]를 한 번 호출한다. 손을 떼면 진행이 취소된다.
class FinishHoldButton extends StatefulWidget {
  final VoidCallback? onCompleted;
  final bool enabled;

  /// 완료까지 눌러야 하는 시간. 기본 3초.
  final Duration holdDuration;

  const FinishHoldButton({
    super.key,
    required this.onCompleted,
    this.enabled = true,
    this.holdDuration = const Duration(seconds: 3),
  });

  @override
  State<FinishHoldButton> createState() => _FinishHoldButtonState();
}

class _FinishHoldButtonState extends State<FinishHoldButton> {
  static const Duration _tick = Duration(milliseconds: 50);

  Timer? _timer;
  double _progress = 0;
  bool _holding = false;
  bool _completed = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant FinishHoldButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _holding) _reset();
  }

  void _start() {
    if (!widget.enabled || _holding || _completed) return;
    _holding = true;
    _progress = 0;
    _timer?.cancel();
    _timer = Timer.periodic(_tick, (timer) {
      if (!mounted || !widget.enabled) {
        timer.cancel();
        _reset();
        return;
      }
      final step = _tick.inMilliseconds /
          widget.holdDuration.inMilliseconds.clamp(1, 1 << 30);
      final next = _progress + step;
      if (next >= 1.0) {
        timer.cancel();
        _holding = false;
        _completed = true;
        setState(() => _progress = 1.0);
        widget.onCompleted?.call();
        return;
      }
      setState(() => _progress = next);
    });
    setState(() {});
  }

  void _reset() {
    _timer?.cancel();
    _timer = null;
    if (_progress == 0 && !_holding && !_completed) return;
    _holding = false;
    _completed = false;
    _progress = 0;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    final foreground = enabled ? AppColors.tealBright : AppColors.textMuted;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '완주·저장, 3초 이상 길게 누르기',
      hint: '3초 동안 누르고 있으면 운동이 종료되고 저장됩니다',
      child: GestureDetector(
        key: const ValueKey('finish-hold-button'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _start(),
        onTapUp: (_) => _reset(),
        onTapCancel: _reset,
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: BoxDecoration(
            color: enabled
                ? AppColors.teal.withValues(alpha: 0.16)
                : const Color(0xFF111923),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: enabled
                  ? AppColors.teal.withValues(alpha: 0.55)
                  : Colors.white.withValues(alpha: 0.12),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_progress > 0)
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          key: const ValueKey('finish-hold-progress'),
                          value: _progress,
                          strokeWidth: 2.6,
                          backgroundColor:
                              AppColors.teal.withValues(alpha: 0.18),
                          valueColor:
                              const AlwaysStoppedAnimation<Color>(
                                  AppColors.tealBright),
                        ),
                      ),
                    Icon(
                      _completed ? Icons.check_rounded : Icons.flag_rounded,
                      size: _progress > 0 ? 13 : 18,
                      color: foreground,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _holding ? '계속 누르세요' : '완주·저장',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
