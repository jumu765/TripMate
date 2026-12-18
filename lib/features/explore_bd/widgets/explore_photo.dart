import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/explore_models.dart';
import 'photo_cache_io.dart'
    if (dart.library.js_interop) 'photo_cache_web.dart';

/// Whether photos are fetched from the network. Widget tests turn this off
/// so they never depend on the internet.
final explorePhotosEnabledProvider = Provider<bool>((ref) => true);

/// A destination photo: cached, decoded at display size, with a soft
/// placeholder while loading and a calm fallback when it cannot load.
class ExplorePhotoView extends ConsumerWidget {
  const ExplorePhotoView({
    super.key,
    required this.photo,
    this.useThumb = true,
    this.fit = BoxFit.cover,
    this.semanticLabel,
  });

  final ExplorePhoto? photo;

  /// Cards use the small rendition; full-screen galleries the large one.
  final bool useThumb;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: const SizedBox.expand(),
    );
    final p = photo;
    if (p == null || !ref.watch(explorePhotosEnabledProvider)) {
      return _Fallback(key: const Key('explore-photo-fallback'));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final width = constraints.maxWidth.isFinite
            ? (constraints.maxWidth * dpr).round().clamp(64, 1600)
            : null;
        return Image(
          image: ResizeImage.resizeIfNeeded(
            width,
            null,
            cachedNetworkImage(useThumb ? p.thumbUrl : p.url),
          ),
          fit: fit,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          semanticLabel: semanticLabel ?? p.caption,
          frameBuilder: (context, child, frame, sync) {
            if (sync) return child;
            return Stack(
              fit: StackFit.expand,
              children: [
                placeholder,
                AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 300),
                  child: child,
                ),
              ],
            );
          },
          errorBuilder: (_, _, _) =>
              const _Fallback(key: Key('explore-photo-fallback')),
        );
      },
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primaryContainer, scheme.tertiaryContainer],
        ),
      ),
      child: Center(
        child: Icon(
          LucideIcons.image,
          size: 32,
          color: scheme.onPrimaryContainer.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}
