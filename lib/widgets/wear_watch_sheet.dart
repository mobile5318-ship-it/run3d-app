import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../services/wear_watch_service.dart';

/// `≡` 메뉴 > 갤럭시 워치 연동 시트 (v1.9.0).
///
/// 연결된 워치 확인 · 실시간 동기화 상태 · 헬스 커넥트 자동 동기화 안내를 보여 준다.
class WearWatchSheet extends StatefulWidget {
  final WearWatchService wear;

  /// 1초마다 '마지막 동기화 시각'을 새로 그린다. (테스트에서는 끈다)
  final bool liveRefresh;

  const WearWatchSheet({
    super.key,
    required this.wear,
    this.liveRefresh = true,
  });

  @override
  State<WearWatchSheet> createState() => _WearWatchSheetState();
}

class _WearWatchSheetState extends State<WearWatchSheet> {
  List<WearWatchInfo> _watches = const [];
  bool _checking = false;
  bool _checked = false;
  int _pingSent = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    if (widget.liveRefresh) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_checking) return;
    setState(() => _checking = true);
    final watches = await widget.wear.getConnectedWatch();
    final ping = watches.isEmpty ? 0 : await widget.wear.requestPing();
    if (!mounted) return;
    setState(() {
      _watches = watches;
      _pingSent = ping;
      _checking = false;
      _checked = true;
    });
  }

  String _clock(DateTime? time) {
    if (time == null) return '아직 없음';
    final t = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.teal.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.watch_rounded,
                      size: 19,
                      color: AppColors.teal,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      '갤럭시 워치 연동',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '닫기',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildConnectionCard(),
              const SizedBox(height: 12),
              _buildSyncCard(),
              const SizedBox(height: 12),
              _buildHealthConnectCard(),
              const SizedBox(height: 12),
              _buildHelpCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConnectionCard() {
    final connected = _watches.isNotEmpty;
    return Container(
      key: const ValueKey('wear-connection-card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: connected
              ? AppColors.teal.withValues(alpha: 0.45)
              : AppColors.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                connected
                    ? Icons.check_circle_rounded
                    : Icons.watch_off_rounded,
                size: 18,
                color: connected ? AppColors.teal : AppColors.textMuted,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _checking && !_checked
                      ? '워치 연결 상태를 확인하는 중...'
                      : connected
                          ? '워치 연결됨 (${_watches.length}대)'
                          : '연결된 워치가 없어요',
                  key: const ValueKey('wear-connection-status'),
                  style: TextStyle(
                    color: connected
                        ? AppColors.tealBright
                        : AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('wear-refresh'),
                onPressed: _checking ? null : _refresh,
                icon: _checking
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: AppColors.teal,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('다시 확인'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.teal,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (connected) ...[
            const SizedBox(height: 6),
            for (final watch in _watches)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const Icon(
                      Icons.watch_rounded,
                      size: 16,
                      color: AppColors.teal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        watch.displayName,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      watch.nearby ? '가까이 있음' : '연결 범위 밖',
                      style: TextStyle(
                        color: watch.nearby
                            ? AppColors.textSecondary
                            : AppColors.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            Text(
              _pingSent > 0
                  ? '워치 앱에 신호를 보냈어요. 워치에서 SparkRun 앱이 열려 있는지 확인해 주세요.'
                  : '워치에 SparkRun 앱을 설치하면 신호를 주고받을 수 있어요.',
              key: const ValueKey('wear-ping-status'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ] else if (_checked) ...[
            const SizedBox(height: 4),
            const Text(
              'Galaxy Wearable 앱에서 워치를 폰에 연결하고, 워치에 SparkRun 앱을 설치한 뒤 '
              '다시 확인을 눌러 주세요.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSyncCard() {
    final wear = widget.wear;
    return Container(
      key: const ValueKey('wear-sync-card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.sync_rounded, size: 18, color: AppColors.teal),
              SizedBox(width: 7),
              Text(
                '실시간 동기화 상태',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '러닝 중에는 폰의 시간 · 거리 · 페이스 · 심박수를 워치로 보내고, '
            '워치의 시작 · 일시정지 · 재개 · 종료 명령을 폰이 바로 받아요.',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          _statusLine(
            '폰 → 워치 마지막 전송',
            wear.lastStateSentAt == null
                ? '아직 없음 (러닝을 시작하면 자동으로 보내요)'
                : _clock(wear.lastStateSentAt),
            key: const ValueKey('wear-last-sent'),
          ),
          _statusLine(
            '워치 → 폰 최근 명령',
            wear.lastCommand == null || wear.lastCommandAt == null
                ? '아직 없음'
                : '${wear.lastCommand!.label} · ${_clock(wear.lastCommandAt)}',
            key: const ValueKey('wear-last-command'),
          ),
          _statusLine(
            '워치 심박수',
            wear.lastHeartRate == null || wear.lastHeartRateAt == null
                ? '아직 없음'
                : '${wear.lastHeartRate} bpm · ${_clock(wear.lastHeartRateAt)}',
            key: const ValueKey('wear-last-heart-rate'),
          ),
        ],
      ),
    );
  }

  Widget _statusLine(String label, String value, {required Key key}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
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
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthConnectCard() {
    return Container(
      key: const ValueKey('wear-health-card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Row(
            children: [
              Icon(Icons.health_and_safety_rounded,
                  size: 18, color: AppColors.teal),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  '헬스 커넥트 자동 동기화 안내',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            '• 워치에서 잰 심박수는 러닝 화면의 심박 칸에 실시간으로 표시돼요.\n'
            '• 완주한 러닝은 내 활동에 자동 저장되고, 삼성 헬스 · Nike Run Club 등 '
            '헬스 커넥트에 기록된 러닝은 ≡ > 헬스 커넥트에서 불러와 3D 지도로 볼 수 있어요.\n'
            '• 워치의 삼성 헬스 기록도 폰의 헬스 커넥트를 통해 자동으로 모아 볼 수 있어요. '
            '(헬스 커넥트 앱 > 내 건강 앱 > SparkRun 권한 허용 필요)',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF111923),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: const Text(
        '워치가 보이지 않을 때: ① Galaxy Wearable 앱에서 워치가 연결되어 있는지 '
        '② 워치에 SparkRun 앱이 설치되어 있는지 ③ 폰과 워치의 Bluetooth · Wi-Fi 가 켜져 있는지 확인해 주세요.',
        style: TextStyle(
          color: AppColors.textMuted,
          fontSize: 11.5,
          height: 1.45,
        ),
      ),
    );
  }
}
