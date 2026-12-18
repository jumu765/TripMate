import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';

import '../../../core/services/image_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';

const countries = [
  'Bangladesh',
  'Bhutan',
  'India',
  'Indonesia',
  'Malaysia',
  'Maldives',
  'Nepal',
  'Pakistan',
  'Singapore',
  'Sri Lanka',
  'Thailand',
  'United Arab Emirates',
  'United Kingdom',
  'United States',
  'Other',
];

/// Large avatar with a camera button for picking a profile photo.
class AvatarPicker extends ConsumerWidget {
  const AvatarPicker({super.key, required this.user, required this.onChanged});

  /// A preview user (name drives the initials, avatarPath the photo).
  final AppUser user;

  /// Called with the new local path, or null when the photo is removed.
  final ValueChanged<String?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final result = await pickImageWithSheet(
      context,
      title: 'Profile photo',
      canRemove: user.avatarPath != null,
    );
    switch (result) {
      case ImagePicked(:final path):
        onChanged(path);
      case ImageRemoved():
        onChanged(null);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        children: [
          Stack(
            children: [
              UserAvatar(user: user, size: 104),
              Positioned(
                right: 0,
                bottom: 0,
                child: Material(
                  color: context.colors.primary,
                  shape: CircleBorder(
                    side: BorderSide(color: context.colors.surface, width: 3),
                  ),
                  child: IconButton(
                    tooltip: 'Change profile photo',
                    onPressed: () => _pick(context),
                    icon: Icon(
                      LucideIcons.camera,
                      size: 18,
                      color: context.colors.onPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (ref.isDemo) ...[
            const SizedBox(height: 8),
            Text(
              'Photo stays on this device for now',
              style: context.text.labelSmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
