import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Image fields hold either a local file path (demo mode, or a photo the
/// user has just picked) or a signed `https` URL from Supabase Storage.
/// In a browser a just-picked photo is a `blob:` address instead of a path.
bool isRemoteImage(String? path) =>
    path != null && (path.startsWith('https://') || path.startsWith('http://'));

/// True when [path] must be loaded over the network (including `blob:` and
/// `data:` addresses in a browser, where there are no local files).
bool _loadsOverNetwork(String path) =>
    isRemoteImage(path) ||
    kIsWeb ||
    path.startsWith('blob:') ||
    path.startsWith('data:');

/// The right [ImageProvider] for a local path or a remote URL.
ImageProvider imageProviderFor(String path) =>
    _loadsOverNetwork(path) ? NetworkImage(path) : FileImage(File(path));

/// An [Image] for a local path or a remote URL.
Widget imageFor(
  String path, {
  BoxFit fit = BoxFit.cover,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  return _loadsOverNetwork(path)
      ? Image.network(path, fit: fit, errorBuilder: errorBuilder)
      : Image.file(File(path), fit: fit, errorBuilder: errorBuilder);
}
