import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/auth_return.dart';
import '../data/explore_models.dart';
import '../explore_strings.dart';
import '../data/explore_providers.dart';
import 'explore_photo.dart';

/// Lucide icon for a category's stored icon name.
IconData exploreCategoryIcon(String? icon) => switch (icon) {
  'waves' => LucideIcons.waves,
  'mountain' => LucideIcons.mountainSnow,
  'trees' => LucideIcons.treePine,
  'droplets' => LucideIcons.droplets,
  'sailboat' => LucideIcons.sailboat,
  'landmark' => LucideIcons.landmark,
  'church' => LucideIcons.church,
  'tent' => LucideIcons.tent,
  'leaf' => LucideIcons.leaf,
  _ => LucideIcons.mapPin,
};

/// Heart button that saves a destination to favourites.
class ExploreSaveButton extends ConsumerWidget {
  const ExploreSaveButton({
    super.key,
    required this.destinationId,
    this.onImage = false,
  });

  final String destinationId;

  /// Draws a translucent dark circle so it reads over photographs.
  final bool onImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved =
        ref.watch(exploreSavedProvider).value?.contains(destinationId) ?? false;
    final icon = Icon(
      saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      color: saved
          ? AppColors.accent
          : (onImage ? Colors.white : context.palette.muted),
    );
    return IconButton(
      key: Key('explore-save-$destinationId'),
      tooltip: saved ? 'Remove from favourites' : 'Save to favourites',
      style: onImage
          ? IconButton.styleFrom(
              backgroundColor: Colors.black.withValues(alpha: 0.35),
            )
          : null,
      onPressed: () {
        // Favourites belong to an account.
        if (!requireSignIn(
          context,
          reason: 'Please log in or create an account to save favourites.',
        )) {
          return;
        }
        reportFailure(
          context,
          ref.read(exploreSavedProvider.notifier).toggle(destinationId),
        );
      },
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        transitionBuilder: (child, a) =>
            ScaleTransition(scale: a, child: child),
        child: KeyedSubtree(key: ValueKey(saved), child: icon),
      ),
    );
  }
}

/// Photo card for horizontal lists and the grid.
class ExploreDestinationCard extends StatelessWidget {
  const ExploreDestinationCard({
    super.key,
    required this.destination,
    required this.category,
    required this.onTap,
    this.width,
  });

  final ExploreDestination destination;
  final ExploreCategory? category;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final d = destination;
    return SizedBox(
      width: width,
      child: Card(
        key: Key('explore-card-${d.id}'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        color: context.colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: context.colors.outlineVariant),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExplorePhotoView(
                      photo: d.coverPhoto,
                      semanticLabel: 'Photo of ${d.name}',
                    ),
                    if (category != null)
                      Positioned(
                        left: 10,
                        top: 10,
                        child: _CategoryPill(category: category!),
                      ),
                    Positioned(
                      right: 4,
                      top: 4,
                      child: ExploreSaveButton(
                        destinationId: d.id,
                        onImage: true,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          LucideIcons.mapPin,
                          size: 13,
                          color: context.palette.muted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${d.district} · ${d.division}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: context.palette.muted,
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
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.category});
  final ExploreCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            exploreCategoryIcon(category.icon),
            size: 12,
            color: Colors.white,
          ),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              category.name.split(' & ').first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Row for the list layout.
class ExploreDestinationTile extends StatelessWidget {
  const ExploreDestinationTile({
    super.key,
    required this.destination,
    required this.category,
    required this.onTap,
  });

  final ExploreDestination destination;
  final ExploreCategory? category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = destination;
    return InkWell(
      key: Key('explore-tile-${d.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: SizedBox(
                width: 96,
                height: 80,
                child: ExplorePhotoView(
                  photo: d.coverPhoto,
                  semanticLabel: 'Photo of ${d.name}',
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${d.locationLabel} · ${d.division}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    d.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            ExploreSaveButton(destinationId: d.id),
          ],
        ),
      ),
    );
  }
}

/// Small label telling the reader how far to trust a piece of content.
class ExploreTrustLabel extends StatelessWidget {
  const ExploreTrustLabel({
    super.key,
    required this.verification,
    this.source,
    this.lastVerifiedOn,
    this.lang = ExploreLang.en,
  });

  final ExploreVerification verification;
  final ExploreSource? source;
  final DateTime? lastVerifiedOn;
  final ExploreLang lang;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (verification) {
      ExploreVerification.verified => (
        LucideIcons.badgeCheck,
        context.palette.positive,
      ),
      ExploreVerification.sourceCited => (
        LucideIcons.bookOpen,
        context.palette.info,
      ),
      ExploreVerification.unverified => (
        LucideIcons.info,
        context.palette.warning,
      ),
    };
    final s = ExploreStrings.of(lang);
    final text = switch (verification) {
      ExploreVerification.verified => s.verifiedOn(
        lastVerifiedOn == null ? null : Dates.day(lastVerifiedOn!),
      ),
      ExploreVerification.sourceCited => s.citedFrom(
        source?.publisher.isNotEmpty == true ? source!.publisher : null,
        source?.retrievedOn == null ? null : Dates.day(source!.retrievedOn!),
        source?.license.isNotEmpty == true ? source!.license : null,
      ),
      ExploreVerification.unverified => s.unverifiedGuidance,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 13, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: context.text.labelSmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
        ),
      ],
    );
  }
}

/// Category shortcut used on Home and in the gallery.
class ExploreCategoryShortcut extends StatelessWidget {
  const ExploreCategoryShortcut({
    super.key,
    required this.category,
    required this.onTap,
    this.selected = false,
  });

  final ExploreCategory category;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 84,
      child: InkWell(
        key: Key('explore-category-${category.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: selected ? c.primary : c.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  exploreCategoryIcon(category.icon),
                  color: selected ? c.onPrimary : c.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                category.name.split(' & ').first,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
