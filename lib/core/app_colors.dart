import 'package:flutter/material.dart';

/// Sheetal brand tokens — matched to the customer and delivery apps.
class AppColors {
  const AppColors._();

  static const primary = Color(0xFFDA3A7B);
  static const primaryDark = Color(0xFFD43375);
  static const hotPink = Color(0xFFEC5BB0);
  static const plum = Color(0xFF2D1A4F);
  static const ink = Color(0xFF1E1726);
  static const purple = Color(0xFF583090);
  static const muted = Color(0xFF6B5F85);
  static const page = Color(0xFFFFF7FB);
  static const line = Color(0xFFF3CEE6);
  static const borderPink = Color(0xFFF2B6DC);
  static const online = Color(0xFF16A34A);
  static const danger = Color(0xFFDC2626);
  static const warning = Color(0xFFB45309);

  static const softMuted = muted;
  static const deepInk = plum;
  static const royalPurple = purple;
  static const linePink = line;
  static const accent = Color(0xFF7FB942);

  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFD43375), Color(0xFFE0508A)],
  );

  static const headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFEC5BB0), Color(0xFFDA3A7B), Color(0xFF6B2D96)],
    stops: [0.0, 0.58, 1.0],
  );

  static const pageGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.55, 1.0],
    colors: [Color(0xFFFFF9FC), Color(0xFFFDF0F8), Color(0xFFF3E8FA)],
  );
}
