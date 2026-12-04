import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheetal_stores/core/app_colors.dart';
import 'package:sheetal_stores/widgets/sheetal_mart_logo.dart';

/// Shared animated background & curved hero header for Login and Register.
class StoreAuthScaffold extends StatefulWidget {
  const StoreAuthScaffold({
    super.key,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.child,
    this.showBack = false,
    this.footer,
  });

  final String badge;
  final String title;
  final String subtitle;
  final Widget child;
  final bool showBack;
  final Widget? footer;

  @override
  State<StoreAuthScaffold> createState() => _StoreAuthScaffoldState();
}

class _StoreAuthScaffoldState extends State<StoreAuthScaffold>
    with TickerProviderStateMixin {
  late final AnimationController _loop;
  late final AnimationController _entry;
  late final Animation<double> _cardFade;
  late final Animation<Offset> _cardSlide;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat();

    _entry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();

    _cardFade = CurvedAnimation(parent: _entry, curve: Curves.easeOutCubic);
    _cardSlide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entry, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _loop.dispose();
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFFF4FA),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Animated ambient background (soft drifting orbs + layered waves).
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _loop,
                  builder: (_, _) => CustomPaint(
                    painter: _AmbientStoreBackgroundPainter(_loop.value),
                  ),
                ),
              ),
            ),

            // Scrollable hero + overlapping form card.
            SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(bottom: bottomPad + 28),
              child: Column(
                children: [
                  ClipPath(
                    clipper: _HeroWaveClipper(),
                    child: Container(
                      width: double.infinity,
                      height: topPad + (widget.showBack ? 282 : 264),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: [0.0, 0.52, 1.0],
                          colors: [
                            Color(0xFFF32C9A),
                            Color(0xFFDA3A7B),
                            Color(0xFF6B2D96),
                          ],
                        ),
                      ),
                      child: AnimatedBuilder(
                        animation: _loop,
                        builder: (_, _) {
                          final t = _loop.value * 2 * math.pi;
                          return Stack(
                            children: [
                              // Soft glowing circles drifting gently.
                              Positioned(
                                top: topPad - 40 + math.sin(t) * 6,
                                right: -30 + math.cos(t) * 6,
                                child: Container(
                                  width: 210,
                                  height: 210,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.09),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 14 + math.cos(t) * 5,
                                left: -44 + math.sin(t) * 5,
                                child: Container(
                                  width: 150,
                                  height: 150,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.06),
                                  ),
                                ),
                              ),

                              // Header copy (optional back button + badge + title + subtitle).
                              Positioned(
                                left: 22,
                                right: 22,
                                top: topPad + 14,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (widget.showBack) ...[
                                      Material(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(12),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(12),
                                          onTap: () => Navigator.of(context).maybePop(),
                                          child: const Padding(
                                            padding: EdgeInsets.all(8),
                                            child: Icon(
                                              Icons.arrow_back_rounded,
                                              color: Colors.white,
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                    ] else
                                      const SizedBox(height: 4),
                                    const SheetalMartLogo(size: 52),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 7,
                                            height: 7,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF86EFAC),
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: const Color(0xFF86EFAC)
                                                      .withValues(alpha: 0.6),
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              widget.badge,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.7,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      widget.title,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.4,
                                        height: 1.1,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      widget.subtitle,
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.92),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),

                  // Overlapping elevated form card.
                  Transform.translate(
                    offset: const Offset(0, -32),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: FadeTransition(
                        opacity: _cardFade,
                        child: SlideTransition(
                          position: _cardSlide,
                          child: Column(
                            children: [
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(26),
                                  border: Border.all(
                                    color: AppColors.line.withValues(alpha: 0.85),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(alpha: 0.12),
                                      blurRadius: 28,
                                      offset: const Offset(0, 14),
                                    ),
                                  ],
                                ),
                                child: widget.child,
                              ),
                              if (widget.footer != null) ...[
                                const SizedBox(height: 14),
                                widget.footer!,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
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

class _HeroWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..lineTo(0, size.height - 34)
      ..quadraticBezierTo(
        size.width * 0.25,
        size.height + 6,
        size.width * 0.55,
        size.height - 22,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height - 46,
        size.width,
        size.height - 18,
      )
      ..lineTo(size.width, 0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _AmbientStoreBackgroundPainter extends CustomPainter {
  _AmbientStoreBackgroundPainter(this.phase);

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final t = phase * 2 * math.pi;

    // Soft floating pastel orbs in the lower background
    final orb1 = Paint()..color = const Color(0xFFEC5BB0).withValues(alpha: 0.08);
    final orb2 = Paint()..color = const Color(0xFF7E2B92).withValues(alpha: 0.07);

    canvas.drawCircle(
      Offset(size.width * 0.14 + math.sin(t) * 10, size.height * 0.72 + math.cos(t) * 8),
      72,
      orb1,
    );
    canvas.drawCircle(
      Offset(size.width * 0.88 + math.cos(t) * 10, size.height * 0.62 + math.sin(t) * 8),
      84,
      orb2,
    );

    // Bottom layered gentle waves
    final waveBack = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height - 96 + math.sin(t) * 6)
      ..quadraticBezierTo(
        size.width * 0.35,
        size.height - 134 + math.cos(t) * 8,
        size.width * 0.7,
        size.height - 84 + math.sin(t) * 6,
      )
      ..quadraticBezierTo(
        size.width * 0.88,
        size.height - 62,
        size.width,
        size.height - 92,
      )
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(
      waveBack,
      Paint()..color = const Color(0xFFF58CCB).withValues(alpha: 0.16),
    );

    final waveFront = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height - 54 + math.cos(t) * 5)
      ..quadraticBezierTo(
        size.width * 0.3,
        size.height - 24,
        size.width * 0.62,
        size.height - 64 + math.sin(t) * 5,
      )
      ..quadraticBezierTo(
        size.width * 0.86,
        size.height - 88,
        size.width,
        size.height - 48,
      )
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(
      waveFront,
      Paint()..color = const Color(0xFF7E2B92).withValues(alpha: 0.11),
    );
  }

  @override
  bool shouldRepaint(covariant _AmbientStoreBackgroundPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

/// Shared styled error box for Auth & Register forms.
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Success / info banner for forgot-password and reset flows.
class AuthInfoBanner extends StatelessWidget {
  const AuthInfoBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.mark_email_read_outlined,
              color: Color(0xFF059669), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF065F46),
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Primary gradient CTA button for Auth & Register forms.
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: busy
            ? LinearGradient(
                colors: [
                  AppColors.primary.withValues(alpha: 0.55),
                  AppColors.purple.withValues(alpha: 0.55),
                ],
              )
            : AppColors.headerGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: busy
            ? const []
            : [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.34),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: busy ? null : onPressed,
          child: SizedBox(
            height: 54,
            width: double.infinity,
            child: Center(
              child: busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: Colors.white, size: 19),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
