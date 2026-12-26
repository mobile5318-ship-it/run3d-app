import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app_colors.dart';
import '../models/run_record.dart';
import '../services/share_card_exporter.dart';
import '../services/share_card_summary.dart';
import '../widgets/share_card_preview.dart';

/// 앨범에서 사진을 고르는 함수. 테스트에서는 가짜 함수를 주입한다.
typedef ShareCardImagePicker = Future<XFile?> Function();

/// 완성된 PNG 파일을 시스템 공유 시트로 넘기는 함수. 테스트에서는 가짜 함수를 주입한다.
typedef ShareCardSharer = Future<void> Function(XFile file, String text);

/// 공유 카드를 PNG 바이트로 캡처하는 함수. 테스트에서는 가짜 함수를 주입한다.
typedef ShareCardCapturer = Future<Uint8List> Function(GlobalKey boundaryKey);

/// 캡처한 PNG 바이트를 파일로 저장하는 함수. 테스트에서는 가짜 함수를 주입한다.
typedef ShareCardWriter = Future<File> Function(Uint8List bytes, String recordId);

/// 완주 기록 SNS 공유 화면 (v1.7.0).
///
/// 앨범(갤러리) 사진 또는 기본 다크 그라데이션 배경 위에 러닝 기록을 얹은
/// 카드를 미리 보여 주고, `공유하기`를 누르면 [RepaintBoundary] 로 고화질 PNG를
/// 렌더링해 Android 시스템 공유 시트(인스타그램 · 카카오톡 등)로 넘긴다.
class ShareCardScreen extends StatefulWidget {
  final RunRecord record;
  final ShareCardImagePicker? pickImage;
  final ShareCardSharer? shareFile;

  /// PNG 저장 폴더. 테스트에서는 임시 폴더를 주입한다.
  final Future<Directory> Function()? directoryProvider;

  /// PNG 캡처 함수. 테스트에서는 가짜 함수를 주입한다.
  final ShareCardCapturer? captureCard;

  /// PNG 저장 함수. 테스트에서는 가짜 함수를 주입한다.
  final ShareCardWriter? writeCard;

  const ShareCardScreen({
    super.key,
    required this.record,
    this.pickImage,
    this.shareFile,
    this.directoryProvider,
    this.captureCard,
    this.writeCard,
  });

  @override
  State<ShareCardScreen> createState() => _ShareCardScreenState();
}

class _ShareCardScreenState extends State<ShareCardScreen> {
  final GlobalKey _boundaryKey = GlobalKey();
  Uint8List? _backgroundBytes;
  bool _busy = false;

  Future<XFile?> _defaultPick() {
    return ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 90,
    );
  }

  Future<void> _defaultShare(XFile file, String text) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [file],
        text: text,
        subject: 'SparkRun 러닝 기록 공유',
        title: 'SparkRun 공유하기',
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(fontSize: 13)),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _pickPhoto() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await (widget.pickImage ?? _defaultPick)();
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        _showMessage('선택한 사진을 읽지 못했어요.');
        return;
      }
      setState(() => _backgroundBytes = bytes);
    } catch (_) {
      _showMessage('앨범에서 사진을 불러오지 못했어요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clearPhoto() {
    if (_busy) return;
    setState(() => _backgroundBytes = null);
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await (widget.captureCard ?? captureShareCard)(_boundaryKey);
      final file = widget.writeCard != null
          ? await widget.writeCard!(bytes, widget.record.id)
          : await writeShareCardPng(
              bytes,
              widget.record.id,
              directoryProvider: widget.directoryProvider,
            );
      final summary = ShareCardSummary.fromRecord(widget.record);
      final xfile = XFile(file.path, mimeType: 'image/png');
      await (widget.shareFile ?? _defaultShare)(xfile, summary.shareText());
    } catch (_) {
      _showMessage('공유 카드를 만들지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text(
          '공유 카드',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            Center(
              child: RepaintBoundary(
                key: _boundaryKey,
                child: ShareCardPreview(
                  key: const ValueKey('share-card-preview'),
                  record: widget.record,
                  backgroundBytes: _backgroundBytes,
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              '앨범 사진을 배경으로 고르거나 기본 배경으로 공유할 수 있어요.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('share-pick-photo'),
                    onPressed: _busy ? null : _pickPhoto,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.teal,
                      side: BorderSide(
                          color: AppColors.teal.withValues(alpha: 0.6)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.photo_library_rounded, size: 18),
                    label: const Text(
                      '앨범 사진 선택',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('share-clear-photo'),
                    onPressed:
                        _busy || _backgroundBytes == null ? null : _clearPhoto,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      side: const BorderSide(color: AppColors.cardBorder),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.gradient_rounded, size: 18),
                    label: const Text(
                      '기본 배경',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const ValueKey('share-submit-button'),
              onPressed: _busy ? null : _share,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.teal,
                foregroundColor: const Color(0xFF04141A),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle:
                    const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
              ),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Color(0xFF04141A),
                      ),
                    )
                  : const Icon(Icons.ios_share_rounded, size: 20),
              label: const Text('공유하기'),
            ),
          ],
        ),
      ),
    );
  }
}
