import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../models/run_data.dart';
import '../models/run_record.dart';
import '../services/activity_stats.dart';
import '../services/run_history_repository.dart';
import '../widgets/activity_bar_chart.dart';
import 'activity_detail_screen.dart';

/// 누적 활동량 정산 화면 (`📊 활동`) — 나이키 런 클럽 '활동' 탭 스타일 (v1.6.0).
///
/// 주 / 월 / 년 / 전체 기간 전환, 기간 선택(예: `2026년 12월`), 큰 총 거리,
/// 러닝 횟수 · 평균 페이스 · 총 시간, 일별/월별 막대 그래프, 최근 활동 목록.
/// 활동을 탭하면 상세 화면으로 가고, 상세에서 `3D 지도로 재생`을 누르면
/// 이 화면이 [RunRecord]를 결과로 pop 해 홈(재생 화면)으로 넘긴다.
class ActivityScreen extends StatefulWidget {
  final RunHistoryRepository history;
  final DateTime Function()? now;

  const ActivityScreen({
    super.key,
    required this.history,
    this.now,
  });

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  ActivityPeriod _period = ActivityPeriod.month;
  late DateTime _anchor;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    final now = _now();
    _anchor = DateTime(now.year, now.month, now.day);
    if (!widget.history.isLoaded) {
      widget.history.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _selectPeriod(ActivityPeriod period) {
    setState(() {
      _period = period;
      final now = _now();
      _anchor = DateTime(now.year, now.month, now.day);
    });
  }

  void _shiftPeriod(int delta) {
    if (_period == ActivityPeriod.all) return;
    setState(() {
      switch (_period) {
        case ActivityPeriod.week:
          _anchor = _anchor.add(Duration(days: 7 * delta));
          break;
        case ActivityPeriod.month:
          _anchor = DateTime(_anchor.year, _anchor.month + delta, 1);
          break;
        case ActivityPeriod.year:
          _anchor = DateTime(_anchor.year + delta, 1, 1);
          break;
        case ActivityPeriod.all:
          break;
      }
    });
  }

  bool get _canGoNext {
    if (_period == ActivityPeriod.all) return false;
    final now = _now();
    final currentStart = ActivityStatsCalculator.periodStart(_period, now);
    final anchorStart = ActivityStatsCalculator.periodStart(_period, _anchor);
    return anchorStart.isBefore(currentStart);
  }

  Future<void> _openDetail(RunRecord record) async {
    final result = await Navigator.of(context).push<RunRecord>(
      MaterialPageRoute(
        builder: (_) => ActivityDetailScreen(
          history: widget.history,
          record: record,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final stats = ActivityStatsCalculator.compute(
      records: widget.history.records,
      period: _period,
      anchor: _anchor,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          '활동',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
        children: [
          _buildPeriodTabs(),
          const SizedBox(height: 14),
          _buildPeriodNav(),
          const SizedBox(height: 12),
          _buildTotal(stats),
          const SizedBox(height: 20),
          _buildSummary(stats),
          const SizedBox(height: 20),
          _buildChartCard(stats),
          const SizedBox(height: 26),
          const Text(
            '최근 활동',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          if (stats.records.isEmpty)
            _buildEmpty()
          else
            for (final record in stats.records) _buildRecordCard(record),
        ],
      ),
    );
  }

  Widget _buildPeriodTabs() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1720),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          for (final period in ActivityPeriod.values)
            Expanded(
              child: _PeriodTab(
                key: ValueKey('activity-tab-${period.name}'),
                label: period.label,
                selected: period == _period,
                onTap: () => _selectPeriod(period),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPeriodNav() {
    final label = ActivityStatsCalculator.periodLabel(_period, _anchor);
    final isAll = _period == ActivityPeriod.all;
    return Row(
      children: [
        if (!isAll)
          _NavArrow(
            key: const ValueKey('period-prev'),
            icon: Icons.chevron_left_rounded,
            tooltip: '이전 기간',
            onTap: () => _shiftPeriod(-1),
          ),
        Expanded(
          child: Text(
            label,
            key: const ValueKey('activity-period-label'),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (!isAll)
          _NavArrow(
            key: const ValueKey('period-next'),
            icon: Icons.chevron_right_rounded,
            tooltip: '다음 기간',
            onTap: _canGoNext ? () => _shiftPeriod(1) : null,
          ),
      ],
    );
  }

  Widget _buildTotal(ActivityStats stats) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          stats.totalDistanceKm.toStringAsFixed(2),
          key: const ValueKey('activity-total-distance'),
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 58,
            fontWeight: FontWeight.w900,
            height: 0.95,
            letterSpacing: -2.5,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '킬로미터',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildSummary(ActivityStats stats) {
    final hasRuns = stats.runCount > 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _SummaryMetric(
            valueKey: const ValueKey('activity-summary-runs'),
            value: '${stats.runCount}',
            label: '러닝',
          ),
        ),
        Expanded(
          child: _SummaryMetric(
            valueKey: const ValueKey('activity-summary-pace'),
            value: RunData.formatPaceQuoted(stats.averagePaceSecondsPerKm),
            label: '평균 페이스',
          ),
        ),
        Expanded(
          child: _SummaryMetric(
            valueKey: const ValueKey('activity-summary-time'),
            value: hasRuns
                ? RunData.formatDurationClock(stats.totalElapsedSeconds)
                : '--',
            label: '시간',
          ),
        ),
      ],
    );
  }

  Widget _buildChartCard(ActivityStats stats) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 16, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: ActivityBarChart(
        buckets: stats.buckets,
        averageLineKm: stats.averageDistancePerRunKm,
        xLabels: _xLabels(stats),
        height: 160,
      ),
    );
  }

  List<String?> _xLabels(ActivityStats stats) {
    final buckets = stats.buckets;
    final n = buckets.length;
    if (n == 0) return const [];
    switch (_period) {
      case ActivityPeriod.week:
        return [for (final b in buckets) b.label];
      case ActivityPeriod.month:
        return [
          for (var i = 0; i < n; i++)
            () {
              final day = i + 1;
              final show = day == 1 || day % 7 == 6 || i == n - 1;
              return show ? buckets[i].label : null;
            }(),
        ];
      case ActivityPeriod.year:
        return [
          for (var i = 0; i < n; i++) i % 3 == 0 ? buckets[i].label : null,
        ];
      case ActivityPeriod.all:
        final step = (n / 6).ceil().clamp(1, n);
        return [
          for (var i = 0; i < n; i++)
            (i == 0 || i == n - 1 || i % step == 0) ? buckets[i].label : null,
        ];
    }
  }

  Widget _buildEmpty() {
    return Container(
      key: const ValueKey('activity-empty'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: const Column(
        children: [
          Icon(Icons.directions_run_rounded, color: AppColors.textMuted, size: 28),
          SizedBox(height: 8),
          Text(
            '이 기간에는 아직 활동이 없어요.',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 4),
          Text(
            '러닝을 완주·저장하면 여기에 자동으로 쌓여요.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordCard(RunRecord record) {
    final date = record.activityTime;
    final pace = RunData.formatPaceQuoted(record.averagePaceSecondsPerKm);
    final duration = RunData.formatDurationClock(record.elapsedSeconds);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('activity-card-${record.id}'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openDetail(record),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.teal.withValues(alpha: 0.30),
                        const Color(0xFF0F2A2A),
                      ],
                    ),
                  ),
                  child: const Icon(Icons.route_rounded,
                      color: AppColors.teal, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${date.year}. ${date.month}. ${date.day}.',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        record.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${record.distanceKm.toStringAsFixed(2)} km · '
                        '$pace · $duration',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: AppColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PeriodTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '기간 $label',
      child: Material(
        color: selected ? AppColors.teal : Colors.transparent,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          borderRadius: BorderRadius.circular(19),
          onTap: onTap,
          child: Container(
            height: 38,
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                color: selected ? const Color(0xFF04141A) : AppColors.textSecondary,
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavArrow extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _NavArrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 24,
      icon: Icon(
        icon,
        color: onTap != null
            ? AppColors.textSecondary
            : AppColors.textMuted.withValues(alpha: 0.4),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final Key? valueKey;
  final String value;
  final String label;

  const _SummaryMetric({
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
            fontSize: 19,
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
