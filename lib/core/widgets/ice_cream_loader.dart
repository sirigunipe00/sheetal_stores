import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';

/// Branded loading indicator used across the store and admin UI.
class IceCreamLoader extends StatelessWidget {
  const IceCreamLoader({
    super.key,
    this.size = 64,
    this.label,
    this.compact = false,
  });

  const IceCreamLoader.small({
    super.key,
    this.size = 22,
  })  : label = null,
        compact = true;

  final double size;
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final indicator = SizedBox(
      width: compact ? size : size * 0.55,
      height: compact ? size : size * 0.55,
      child: CircularProgressIndicator(
        strokeWidth: compact ? 2.2 : 3,
        color: AppColors.primary,
      ),
    );

    if (compact) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: indicator),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFFFEEF6),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.22),
              width: 1.5,
            ),
          ),
          alignment: Alignment.center,
          child: indicator,
        ),
        if (label != null && label!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            label!,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.softMuted,
            ),
          ),
        ],
      ],
    );
  }
}