import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../services/tts_service.dart';

/// `≡` 메뉴의 "음성 안내 상태" — TTS 엔진 · 선택된 보이스 · 볼륨 진단 시트.
class VoiceStatusSheet extends StatefulWidget {
  final TtsStatus initialStatus;
  final Future<TtsStatus> Function() onRefresh;

  const VoiceStatusSheet({
    super.key,
    required this.initialStatus,
    required this.onRefresh,
  });

  @override
  State<VoiceStatusSheet> createState() => _VoiceStatusSheetState();
}

class _VoiceStatusSheetState extends State<VoiceStatusSheet> {
  late TtsStatus _status = widget.initialStatus;
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    TtsStatus next;
    try {
      next = await widget.onRefresh();
    } catch (_) {
      next = _status;
    }
    if (!mounted) return;
    setState(() {
      _status = next;
      _refreshing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _status.ready;
    final failed = !ready &&
        _status.state != null &&
        _status.state != 'NONE' &&
        _status.state != 'INITIALIZING';
    final badgeColor = failed
        ? AppColors.heart
        : ready
            ? AppColors.teal
            : AppColors.textSecondary;

    final engineText = (_status.engine?.trim().isNotEmpty ?? false)
        ? _status.engine!.trim()
        : '기본 TTS 엔진';
    final packageText = _status.enginePackage?.trim();
    final languageText = _status.language?.trim();
    final volumeText = _status.mediaVolume != null
        ? '${_status.mediaVolume} / ${_status.mediaVolumeMax ?? '-'}'
            '${_status.mediaVolume == 0 ? ' (볼륨을 올려 주세요)' : ''}'
        : '--';

    return SafeArea(
      top: false,
      child: Padding(
        key: const ValueKey('voice-status-sheet'),
        padding: EdgeInsets.fromLTRB(
          18,
          10,
          18,
          14 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textMuted,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Row(
                children: [
                  Icon(Icons.record_voice_over_rounded,
                      size: 20, color: AppColors.teal),
                  SizedBox(width: 8),
                  Text(
                    '음성 안내 상태',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Spacer(),
                  Text(
                    '항상 켜짐',
                    style: TextStyle(
                      color: AppColors.teal,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF111923),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: badgeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _status.badgeText,
                        key: const ValueKey('voice-status-badge'),
                        style: TextStyle(
                          color: badgeColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _row('보이스', _status.voiceLabel, key: const ValueKey('voice-status-voice')),
              _row(
                '엔진',
                packageText == null || packageText.isEmpty
                    ? engineText
                    : '$engineText · $packageText',
              ),
              _row(
                '언어',
                languageText == null || languageText.isEmpty
                    ? (_status.korean ? '한국어' : '--')
                    : '$languageText · ${_status.korean ? '한국어' : '한국어 음성 없음'}',
              ),
              _row('미디어 볼륨', volumeText),
              _row('초기화 상태', _status.state ?? '--'),
              if (_status.lastError != null &&
                  _status.lastError!.trim().isNotEmpty)
                _row('마지막 오류', _status.lastError!.trim()),
              const SizedBox(height: 6),
              const Text(
                '한국어 여성 아나운서 톤 보이스를 우선 선택하고, 피치 1.08 · 말하기 속도 0.98을 기본 적용합니다.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('voice-status-refresh'),
                      onPressed: _refreshing ? null : _refresh,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.cardBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: _refreshing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.teal,
                              ),
                            )
                          : const Text('다시 확인'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.teal,
                        foregroundColor: const Color(0xFF04141A),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        '닫기',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value, {Key? key}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              key: key,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
