import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

/// An image ready for Supabase Storage: bytes in a format every browser and
/// phone can show (JPEG, PNG or WebP) and within the bucket's size limit.
class PreparedImage {
  const PreparedImage(this.bytes, this.contentType);
  final Uint8List bytes;
  final String contentType;

  /// File extension for the storage path.
  String get extension => switch (contentType) {
    'image/jpeg' => 'jpg',
    'image/png' => 'png',
    _ => 'webp',
  };
}

/// Thrown when a picked file is not an image this device can read.
class UnreadableImageException implements Exception {
  const UnreadableImageException();
}

/// Formats uploaded unchanged: every browser and phone can display them.
const _displayable = {'image/jpeg', 'image/png', 'image/webp'};

/// The image format from the file's first bytes (its "magic number"), or
/// null when it is not a known image. File names are not trusted: in a
/// browser a picked photo is a `blob:` address with no extension.
String? sniffImageType(Uint8List b) {
  bool at(int offset, List<int> sig) {
    if (b.length < offset + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[offset + i] != sig[i]) return false;
    }
    return true;
  }

  if (at(0, [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (at(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return 'image/png';
  }
  if (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)) return 'image/webp';
  if (at(0, 'GIF8'.codeUnits)) return 'image/gif';
  if (at(0, 'BM'.codeUnits)) return 'image/bmp';
  if (at(0, [0x49, 0x49, 0x2A, 0x00]) || at(0, [0x4D, 0x4D, 0x00, 0x2A])) {
    return 'image/tiff';
  }
  if (at(0, [0x00, 0x00, 0x01, 0x00])) return 'image/x-icon';
  if (at(4, 'ftyp'.codeUnits) && b.length >= 12) {
    final brand = String.fromCharCodes(b.sublist(8, 12));
    if (brand.startsWith('avi')) return 'image/avif';
    if (const {
      'heic',
      'heix',
      'hevc',
      'hevx',
      'heim',
      'heis',
      'mif1',
      'msf1',
    }.contains(brand)) {
      return 'image/heic';
    }
  }
  return null;
}

/// Reads a picked image (a file path on a phone, a `blob:` address in a
/// browser) and prepares it for upload.
Future<PreparedImage> prepareImageForUpload(
  String pickedPath, {
  required int maxBytes,
  int maxDimension = 1600,
}) async {
  final bytes = await XFile(pickedPath).readAsBytes();
  return prepareImageBytes(
    bytes,
    maxBytes: maxBytes,
    maxDimension: maxDimension,
  );
}

/// JPEG, PNG and WebP within [maxBytes] are kept as they are. Anything else
/// the device can decode (GIF, BMP, HEIC, AVIF, TIFF, ... depending on the
/// platform) and any image that is too large is converted to PNG, scaled
/// down until it fits. Throws [UnreadableImageException] if it cannot be
/// decoded at all.
Future<PreparedImage> prepareImageBytes(
  Uint8List bytes, {
  required int maxBytes,
  int maxDimension = 1600,
}) async {
  final type = sniffImageType(bytes);
  if (type != null && _displayable.contains(type) && bytes.length <= maxBytes) {
    return PreparedImage(bytes, type);
  }

  final ui.Image original;
  try {
    original = await _decode(bytes);
  } catch (_) {
    throw const UnreadableImageException();
  }
  var longest = math.min(
    math.max(original.width, original.height),
    maxDimension,
  );
  original.dispose();

  for (var attempt = 0; attempt < 8; attempt++) {
    final png = await _toPng(bytes, longest);
    if (png.length <= maxBytes) return PreparedImage(png, 'image/png');
    if (longest <= 64) break;
    longest = math.max(64, (longest * 0.75).floor());
  }
  throw const UnreadableImageException();
}

Future<ui.Image> _decode(Uint8List bytes, {int? longest}) async {
  int? w, h;
  if (longest != null) {
    final probe = await _decode(bytes);
    final landscape = probe.width >= probe.height;
    probe.dispose();
    if (landscape) {
      w = longest;
    } else {
      h = longest;
    }
  }
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: w,
    targetHeight: h,
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<Uint8List> _toPng(Uint8List bytes, int longest) async {
  final image = await _decode(bytes, longest: longest);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const UnreadableImageException();
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
