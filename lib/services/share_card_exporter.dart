import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../widgets/share_card_preview.dart';

/// 공유 카드 위젯([RepaintBoundary])을 고화질 PNG 바이트로 렌더링한다 (v1.7.0).
Future<Uint8List> captureShareCard(
  GlobalKey boundaryKey, {
  double pixelRatio = ShareCardPreview.exportPixelRatio,
}) async {
  final object = boundaryKey.currentContext?.findRenderObject();
  if (object is! RenderRepaintBoundary) {
    throw StateError('공유 카드를 찾을 수 없어요.');
  }
  final image = await object.toImage(pixelRatio: pixelRatio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('공유 카드 PNG 인코딩에 실패했어요.');
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// 렌더링한 PNG 를 앱 문서 폴더의 `share_cards/run3d_<id>.png` 로 저장한다.
Future<File> writeShareCardPng(
  Uint8List bytes,
  String recordId, {
  Future<Directory> Function()? directoryProvider,
}) async {
  final dir = await (directoryProvider ?? getApplicationDocumentsDirectory)();
  final outDir = Directory('${dir.path}/share_cards');
  if (!await outDir.exists()) {
    await outDir.create(recursive: true);
  }
  final safeId = recordId.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
  final file = File('${outDir.path}/run3d_$safeId.png');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}
