import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// TripMate logo mark: a map pin over a gradient tile.
class TripMateLogo extends StatelessWidget {
  const TripMateLogo({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF14B8A6), AppColors.primary],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: size * 0.4,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(LucideIcons.mapPin, color: Colors.white, size: size * 0.52),
          Positioned(
            right: size * 0.16,
            top: size * 0.16,
            child: Container(
              width: size * 0.18,
              height: size * 0.18,
              decoration: const BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Page-header brand block: the logo, the "TripMate" name and, below it, an
/// optional tagline. Fills the width it is given: on narrow screens the name
/// scales down and the tagline is cut with an ellipsis, never overflowing.
class TripMateBrandHeader extends StatelessWidget {
  const TripMateBrandHeader({
    super.key,
    this.logoSize = 40,
    this.tagline = 'Explore. Connect. Travel.',
  });

  final double logoSize;
  final String? tagline;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        TripMateLogo(size: logoSize),
        SizedBox(width: logoSize * 0.3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Trip',
                        style: TextStyle(color: context.colors.onSurface),
                      ),
                      const TextSpan(
                        text: 'Mate',
                        style: TextStyle(color: AppColors.accent),
                      ),
                    ],
                  ),
                  style: context.text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    height: 1.15,
                  ),
                ),
              ),
              if (tagline != null)
                Text(
                  tagline!,
                  key: const Key('brand-tagline'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Logo with the "TripMate" wordmark.
class TripMateWordmark extends StatelessWidget {
  const TripMateWordmark({super.key, this.size = 40, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TripMateLogo(size: size),
        SizedBox(width: size * 0.3),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Trip',
                style: TextStyle(color: color ?? context.colors.onSurface),
              ),
              const TextSpan(
                text: 'Mate',
                style: TextStyle(color: AppColors.accent),
              ),
            ],
          ),
          style: context.text.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: size * 0.62,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}
