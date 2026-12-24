import 'package:material_ui/material_ui.dart';

/// Run3D 화면 전반에서 쓰는 색상 (레퍼런스 프레임 기준).
class AppColors {
  AppColors._();

  static const Color background = Color(0xFF06090D);
  static const Color card = Color(0xFF0D1219);
  static const Color cardTranslucent = Color(0xE0101720);
  static const Color cardBorder = Color(0x1FFFFFFF);
  static const Color divider = Color(0x14FFFFFF);

  static const Color textPrimary = Color(0xFFF5F7FA);
  static const Color textSecondary = Color(0xFF8C96A5);
  static const Color textMuted = Color(0xFF5E6A7B);

  /// 현재 페이스 · 경로선 · 재생 강조 색 (네온 청록).
  static const Color teal = Color(0xFF2EE6C5);
  static const Color tealBright = Color(0xFF5CF5DD);

  /// 심박 강조 색.
  static const Color heart = Color(0xFFFF5A6E);

  /// 그래프 고도(파랑) 색.
  static const Color elevationBlue = Color(0xFF4D8DFF);
  static const Color elevationBlueDeep = Color(0xFF2563EB);

  /// 그래프 배경.
  static const Color chartBackgroundTop = Color(0xFF0F1B2E);
  static const Color chartBackgroundBottom = Color(0xFF0A1220);

  /// 지도 로딩 배경.
  static const Color mapBackground = Color(0xFF0B0F14);
}
