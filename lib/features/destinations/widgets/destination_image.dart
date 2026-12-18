import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/destination.dart';

/// A destination's bundled photo, filling its box.
///
/// Shows the photo's average colour while it decodes, fades the photo in,
/// and falls back to a branded placeholder if the asset cannot be loaded.
/// Decodes at the size it is drawn ([cacheWidth]) instead of full size.
class DestinationImage extends StatelessWidget {
  const DestinationImage({super.key, required this.destination});

  final FeaturedDestination destination;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final w = box.maxWidth.isFinite ? box.maxWidth : 400.0;
        // Never decode wider than the bundled file (1280 px).
        final cacheWidth = (w * dpr).clamp(320, 1280).round();
        return ColoredBox(
          color: destination.placeholderColor,
          child: Image.asset(
            destination.imageAsset,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: cacheWidth,
            gaplessPlayback: true,
            semanticLabel: 'Photo of ${destination.name}',
            frameBuilder: (context, child, frame, wasSync) {
              if (wasSync) return child;
              return AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut,
                child: child,
              );
            },
            errorBuilder: (context, error, stack) =>
                _Fallback(destination: destination),
          ),
        );
      },
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.destination});
  final FeaturedDestination destination;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const Key('destination-image-fallback'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(destination.placeholderColor, Colors.white, 0.18)!,
            destination.placeholderColor,
          ],
        ),
      ),
      child: const Center(
        child: Icon(LucideIcons.mountainSnow, color: Colors.white38, size: 56),
      ),
    );
  }
}
