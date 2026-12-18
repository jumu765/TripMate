import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/app_user.dart';
import '../../data/repositories/selectors.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/image_source.dart';

/// Circular avatar showing the user's photo or coloured initials.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.size = 40, this.ring});

  final AppUser? user;
  final double size;

  /// Optional ring colour (e.g. to separate stacked avatars).
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final color = u == null
        ? context.palette.muted
        : AppColors.people[u.colorIndex % AppColors.people.length];
    final initials = u == null ? '?' : initialsOf(u.name);

    Widget content = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: context.isDark ? 0.35 : 0.16),
        image: u?.avatarPath != null
            ? DecorationImage(
                image: imageProviderFor(u!.avatarPath!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: u?.avatarPath != null
          ? null
          : Text(
              initials,
              style: TextStyle(
                color: context.isDark ? Colors.white : color,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.36,
              ),
            ),
    );

    if (ring != null) {
      content = Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
        child: content,
      );
    }
    return Semantics(label: u?.name ?? 'Unknown user', child: content);
  }
}

/// Looks the user up by id, then renders a [UserAvatar].
class UserAvatarById extends ConsumerWidget {
  const UserAvatarById({super.key, required this.userId, this.size = 40});

  final String userId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return UserAvatar(user: ref.watch(userByIdProvider(userId)), size: size);
  }
}

/// Overlapping avatars, e.g. "+3" member previews on trip cards.
class AvatarStack extends ConsumerWidget {
  const AvatarStack({
    super.key,
    required this.userIds,
    this.size = 28,
    this.max = 4,
  });

  final List<String> userIds;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = userIds.take(max).toList();
    final extra = userIds.length - shown.length;
    final ring = Theme.of(context).colorScheme.surface;
    final step = size * 0.68;
    final count = shown.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      height: size + 4,
      width: count == 0 ? 0 : step * (count - 1) + size + 4,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * step,
              child: UserAvatar(
                user: ref.watch(userByIdProvider(shown[i])),
                size: size,
                ring: ring,
              ),
            ),
          if (extra > 0)
            Positioned(
              left: shown.length * step,
              child: Container(
                width: size + 4,
                height: size + 4,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.palette.surfaceAlt,
                  border: Border.all(color: ring, width: 2),
                ),
                child: Text(
                  '+$extra',
                  style: context.text.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
