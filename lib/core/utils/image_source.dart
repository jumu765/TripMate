import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Image fields hold either a local file path (demo mode, or a photo the
/// user has just picked) or a signed `https` URL from Supabase Storage.
bool isRemoteImage(String? path) =>
    path != null && (path.startsWith('https://') || path.startsWith('http://'));

/// The right [ImageProvider] for a local path or a remote URL.
ImageProvider imageProviderFor(String path) =>
    isRemoteImage(path) ? NetworkImage(path) : FileImage(File(path));

/// An [Image] for a local path or a remote URL.
Widget imageFor(
  String path, {
  BoxFit fit = BoxFit.cover,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  return isRemoteImage(path)
      ? Image.network(path, fit: fit, errorBuilder: errorBuilder)
      : Image.file(File(path), fit: fit, errorBuilder: errorBuilder);
}
