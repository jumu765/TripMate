import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/feedback.dart';

/// Result of [pickImageWithSheet].
sealed class ImagePickResult {
  const ImagePickResult();
}

class ImagePicked extends ImagePickResult {
  const ImagePicked(this.path);
  final String path;
}

class ImageRemoved extends ImagePickResult {
  const ImageRemoved();
}

/// Shows a bottom sheet (camera / gallery / remove) and picks an image.
///
/// The picked file stays on this device. Uploading to Supabase Storage is
/// planned for the backend phase. Returns null if the user cancels.
Future<ImagePickResult?> pickImageWithSheet(
  BuildContext context, {
  required String title,
  bool canRemove = false,
}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: const Icon(LucideIcons.camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            if (canRemove)
              ListTile(
                leading: Icon(
                  LucideIcons.trash2,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Remove photo',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    ),
  );
  if (choice == null) return null;
  if (choice == 'remove') return const ImageRemoved();
  try {
    final file = await ImagePicker().pickImage(
      source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;
    return ImagePicked(file.path);
  } on PlatformException catch (e) {
    if (context.mounted) {
      showError(context, 'Could not open the $choice: ${e.message ?? e.code}');
    }
    return null;
  }
}
