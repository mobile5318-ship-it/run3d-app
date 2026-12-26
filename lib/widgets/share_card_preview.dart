import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/run_record.dart';
import '../services/share_card_summary.dart';

/// 완주 기록 공유 카드 미리보기 (나이키 런 클럽 스타일 · v1.7.0).
///
/// 앨범에서 고른 사진([backgroundBytes]) 또는 기본 다크/그라데이션 배경 위에
/// 큰 거리(km) · 페이스 · 시간 · 날짜 · 제목 · SparkRun 워터마크를 얹는다.
/// [RepaintBoundary] 로 감싸 고화질 PNG(1080×1350)로 렌더링한다.
class ShareCardPreview extends StatelessWidget {
  /// 카드 논리 크기(px). 3배 렌더링 시 1080×1350 PNG.
  static const double width = 360;
  static const double height = 450;
  static const double exportPixelRatio = 3.0;

  final RunRecord record;

  /// 앨범에서 고른 배경 사진 바이트. null 이면 기본 그라데이션 배경.
  final Uint8List? backgroundBytes;

  const ShareCardPreview({
    super.key,
    required this.record,
    this.backgroundBytes,
  });

  @override
  Widget build(BuildContext context) {
    final summary = ShareCardSummary.fromRecord(record);
    final hasPhoto = backgroundBytes != null && backgroundBytes!.isNotEmpty;
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasPhoto)
              Image.memory(
                backgroundBytes!,
                key: const ValueKey('share-card-photo'),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => const _DefaultBackdrop(),
              )
            else
              const _DefaultBackdrop(key: ValueKey('share-card-default-bg')),
            // 글자가 사진 위에서도 잘 보이도록 위·아래 어두운 그라데이션.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x66000000),
                    Color(0x00000000),
                    Color(0x99000000),
                    Color(0xE6000000),
                  ],
                  stops: [0.0, 0.32, 0.68, 1.0],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 상단 브랜드.
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 18,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2EE6C5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'SparkRun',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        summary.dateText,
                        key: const ValueKey('share-card-date'),
                        style: const TextStyle(
                          color: Color(0xE6FFFFFF),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  // 활동 제목.
                  Text(
                    summary.title,
                    key: const ValueKey('share-card-title'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xE6FFFFFF),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  // 큰 거리 숫자. (좁은 폭·큰 글꼴에서도 넘치지 않도록 자동 축소)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          summary.kmText,
                          key: const ValueKey('share-card-km'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 82,
                            fontWeight: FontWeight.w900,
                            height: 0.9,
                            letterSpacing: -3.0,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          summary.kmUnit,
                          style: const TextStyle(
                            color: Color(0xFF2EE6C5),
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(height: 1, color: const Color(0x33FFFFFF)),
                  const SizedBox(height: 12),
                  // 페이스 · 시간 · 칼로리.
                  Row(
                    children: [
                      Expanded(
                        child: _CardMetric(
                          valueKey: const ValueKey('share-card-pace'),
                          value: summary.paceText,
                          label: 'PACE',
                        ),
                      ),
                      Expanded(
                        child: _CardMetric(
                          valueKey: const ValueKey('share-card-duration'),
                          value: summary.durationText,
                          label: 'TIME',
                        ),
                      ),
                      Expanded(
                        child: _CardMetric(
                          valueKey: const ValueKey('share-card-calories'),
                          value: summary.caloriesText,
                          label: 'CAL',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 하단 워터마크.
                  const Row(
                    children: [
                      Icon(Icons.speed_rounded,
                          size: 13, color: Color(0xB3FFFFFF)),
                      SizedBox(width: 5),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'SPARKRUN · 3D RUNNING TRACKER',
                            key: ValueKey('share-card-watermark'),
                            maxLines: 1,
                            style: TextStyle(
                              color: Color(0xB3FFFFFF),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.3,
                            ),
                          ),
                        ),
                      ),
                    ],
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

/// 기본 다크/그라데이션 배경 (사진을 고르지 않았을 때).
class _DefaultBackdrop extends StatelessWidget {
  const _DefaultBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0B2B30),
            Color(0xFF07131A),
            Color(0xFF04070B),
          ],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: Align(
        alignment: Alignment(-0.9, -0.55),
        child: Icon(
          Icons.directions_run_rounded,
          size: 150,
          color: Color(0x172EE6C5),
        ),
      ),
    );
  }
}

class _CardMetric extends StatelessWidget {
  final Key? valueKey;
  final String value;
  final String label;

  const _CardMetric({
    this.valueKey,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          key: valueKey,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xB3FFFFFF),
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
          ),
        ),
      ],
    );
  }
}
