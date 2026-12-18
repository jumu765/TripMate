// Disk-cached network images for Android / desktop.
//
// Photos are downloaded once into the app's temporary directory (which the
// OS may clear) and read from disk afterwards, so browsing works offline and
// does not re-download. The in-memory ImageCache still applies on top.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

ImageProvider<Object> cachedNetworkImage(String url) =>
    DiskCachedNetworkImage(url);

class DiskCachedNetworkImage extends ImageProvider<DiskCachedNetworkImage> {
  const DiskCachedNetworkImage(this.url);

  final String url;

  /// Upper bound of cached files; the oldest are removed beyond it.
  static const maxFiles = 400;
  static const _userAgent = 'TripMate/1.0 (Android; travel guide photos)';
  static Directory? _dir;
  static bool _pruned = false;

  @override
  Future<DiskCachedNetworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    DiskCachedNetworkImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(decode),
    scale: 1,
    debugLabel: url,
  );

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await _bytes();
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  Future<Uint8List> _bytes() async {
    final dir = _dir ??= Directory(
      '${Directory.systemTemp.path}/tripmate_explore_photos',
    );
    final file = File('${dir.path}/${_fileName(url)}');
    if (await file.exists()) {
      final cached = await file.readAsBytes();
      if (cached.isNotEmpty) return cached;
    }
    final bytes = await _download();
    try {
      await dir.create(recursive: true);
      // Write to a temp name first so a half-written file is never read.
      final part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
      if (!_pruned) {
        _pruned = true;
        await _prune(dir);
      }
    } catch (_) {
      // Caching is best effort; the image is still shown.
    }
    return bytes;
  }

  Future<Uint8List> _download() async {
    final client = HttpClient()..userAgent = _userAgent;
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw NetworkImageLoadException(
          statusCode: response.statusCode,
          uri: Uri.parse(url),
        );
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      if (bytes.isEmpty) throw StateError('Empty image: $url');
      return bytes;
    } finally {
      client.close();
    }
  }

  static Future<void> _prune(Directory dir) async {
    final files = <File>[];
    await for (final e in dir.list()) {
      if (e is File) files.add(e);
    }
    if (files.length <= maxFiles) return;
    final dated = [for (final f in files) (f, await f.lastModified())]
      ..sort((a, b) => a.$2.compareTo(b.$2));
    for (final (f, _) in dated.take(files.length - maxFiles)) {
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  /// A stable, file-system-safe name for [url].
  static String _fileName(String url) {
    var h1 = 0x811c9dc5, h2 = 0;
    for (final c in url.codeUnits) {
      h1 = ((h1 ^ c) * 0x01000193) & 0xffffffff;
      h2 = (h2 * 31 + c) & 0xffffffff;
    }
    return '${h1.toRadixString(16)}${h2.toRadixString(16)}.img';
  }

  @override
  bool operator ==(Object other) =>
      other is DiskCachedNetworkImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'DiskCachedNetworkImage("$url")';
}
