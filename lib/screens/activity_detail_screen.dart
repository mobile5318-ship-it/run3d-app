import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_data.dart';
import '../models/run_record.dart';
import '../services/run_history_repository.dart';
import '../services/run_progress.dart';
import 'share_card_screen.dart';

/// 최근 활동 카드를 탭했을 때 여는 상세 기록 화면 (v1.6.0).
///
/// 날짜·시간, 제목 수정, 큰 거리 숫자, 페이스 · 시간 · 칼로리 추정 · 고도 상승,
/// 1km 구간 기록, 그리고 "3D 지도로 재생" 버튼을 보여 준다.
/// 재생 버튼을 누르면 [Navigator.pop] 으로 이 화면의 [RunRecord]를 돌려준다.
class ActivityDetailScreen extends StatefulWidget {
  final RunHistoryRepository history;
  final RunRecord record;

  const ActivityDetailScreen({
    super.key,
    required this.history,
    required this.record,
  });

  @override
  State<ActivityDetailScreen> createState() => _ActivityDetailScreenState();
}

class _ActivityDetailScreenState extends State<ActivityDetailScreen> {
  late RunRecord _record;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
  }

  Future<void> _editTitle() async {
    final controller = TextEditingController(text: _record.title);
    final next = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.cardBorder),
        ),
        title: const Text(
          '활동 제목 수정',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: TextField(
          key: const ValueKey('detail-title-field'),
          controller: controller,
          autofocus: true,
          maxLength: 40,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: const InputDecoration(
            hintText: '예: 금요일 오후 러닝',
            hintStyle: TextStyle(color: AppColors.textMuted),
            counterStyle: TextStyle(color: AppColors.textMuted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(
              '취소',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          FilledButton(
            key: const ValueKey('detail-title-save'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: const Color(0xFF04141A),
              textStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (!mounted || next == null || next.isEmpty || next == _record.title) {
      return;
    }
    final ok = await widget.history.updateTitle(_record.id, next);
    if (!mounted) return;
    setState(() {
      if (ok) _record = _record.copyWith(title: next);
    });
  }

  Future<void> _openShareCard() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShareCardScreen(record: _record),
      ),
    );
  }

  double? _avgCadence() {
    var sum = 0;
    var count = 0;
    for (final p in _record.points) {
      final c = p.cadence;
      if (c != null && c > 0) {
        sum += c;
        count++;
      }
    }
    return count == 0 ? null : sum / count;
  }

  double? _avgHeartRate() {
    var sum = 0;
    var count = 0;
    for (final p in _record.points) {
      final hr = p.hr;
      if (hr != null && hr > 0) {
        sum += hr;
        count++;
      }
    }
    return count == 0 ? null : sum / count;
  }

  List<KmSplit> get _splits {
    if (_record.splits.isNotEmpty) return _record.splits;
    final data = _record.toRunData();
    if (data.points.length < 2) return const [];
    return KmSplit.fromMarkers(data.kmMarkers, data.elapsed);
  }

  @override
  Widget build(BuildContext context) {
    final date = _record.activityTime;
    final pace = RunData.formatPaceQuoted(_record.averagePaceSecondsPerKm);
    final duration = RunData.formatDurationClock(_record.elapsedSeconds);
    final cadence = _avgCadence();
    final heartRate = _avgHeartRate();
    final splits = _splits;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          '활동 상세',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
            RunRecord.formatDateTimeLabel(date),
            key: const ValueKey('detail-datetime'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  _record.title,
                  key: const ValueKey('detail-title'),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('detail-title-edit'),
                onPressed: _editTitle,
                tooltip: '제목 수정',
                icon: const Icon(Icons.edit_rounded,
                    size: 20, color: AppColors.textSecondary),
              ),
            ],
          ),
          const Divider(color: AppColors.divider, height: 14),
          const SizedBox(height: 8),
          Text(
            _record.distanceKm.toStringAsFixed(2),
            key: const ValueKey('detail-distance'),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 66,
              fontWeight: FontWeight.w900,
              height: 0.95,
              letterSpacing: -2.5,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '킬로미터',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: _DetailMetric(
                  valueKey: const ValueKey('detail-pace'),
                  value: pace,
                  label: '페이스',
                ),
              ),
              Expanded(
                child: _DetailMetric(
                  valueKey: const ValueKey('detail-duration'),
                  value: duration,
                  label: '시간',
                ),
              ),
              Expanded(
                child: _DetailMetric(
                  valueKey: const ValueKey('detail-calories'),
                  value: '${_record.estimatedCalories}',
                  label: '칼로리 (추정)',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _DetailMetric(
                  valueKey: const ValueKey('detail-elevation'),
                  value: '${_record.elevationGainMeters.round()} m',
                  label: '고도 상승',
                ),
              ),
              Expanded(
                child: _DetailMetric(
                  valueKey: const ValueKey('detail-cadence'),
                  value: cadence == null ? '--' : cadence.round().toString(),
                  label: '케이던스',
                ),
              ),
              Expanded(
                child: _DetailMetric(
                  valueKey: const ValueKey('detail-heart-rate'),
                  value: heartRate == null ? '--' : heartRate.round().toString(),
                  label: '평균 심박수',
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          _buildMapCard(),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('detail-share-button'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: const Color(0xFF04141A),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            onPressed: _openShareCard,
            icon: const Icon(Icons.ios_share_rounded, size: 20),
            label: const Text('공유하기'),
          ),
          const SizedBox(height: 24),
          const Text(
            '1km 구간 기록',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          if (splits.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: const Text(
                '1km를 넘지 않아 구간 기록이 없어요.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            )
          else
            for (final split in splits) _buildSplitRow(split),
          const SizedBox(height: 8),
          Text(
            '기록 기기 · ${_record.device} · ${_record.points.length}개 지점',
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF10222A), Color(0xFF0A141A)],
        ),
        border: Border.all(color: AppColors.teal.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.public_rounded,
                    color: AppColors.teal, size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '3D 위성 지도 경로',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '이 러닝의 GPS 경로를 3D 지도에서 따라가며 재생해요.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('detail-replay-button'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: const Color(0xFF04141A),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            onPressed: () => Navigator.of(context).pop(_record),
            icon: const Icon(Icons.play_arrow_rounded, size: 22),
            label: const Text('3D 지도로 재생'),
          ),
        ],
      ),
    );
  }

  Widget _buildSplitRow(KmSplit split) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        key: ValueKey('detail-split-${split.km}'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Text(
                '${split.km}',
                style: const TextStyle(
                  color: AppColors.teal,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${split.km} km',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              RunData.formatPaceQuoted(split.splitSeconds),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              RunData.formatDurationClock(split.elapsedSeconds),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailMetric extends StatelessWidget {
  final Key? valueKey;
  final String value;
  final String label;

  const _DetailMetric({
    this.valueKey,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          key: valueKey,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
