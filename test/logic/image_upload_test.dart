// Picked photos are prepared before upload: the real format is read from
// the bytes (a browser gives a blob: address with no file extension), JPEG,
// PNG and WebP are kept, and any other format the device can decode, or an
// image over the bucket limit, becomes a PNG that every browser can show.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/core/services/image_upload.dart';

Uint8List _hex(String h) => Uint8List.fromList([
  for (var i = 0; i < h.length; i += 2)
    int.parse(h.substring(i, i + 2), radix: 16),
]);

/// A 1×1 GIF (header, screen, 2-colour table, image, LZW data, trailer).
final _gif = Uint8List.fromList([
  ...'GIF89a'.codeUnits,
  1, 0, 1, 0, 0x80, 0, 0, // 1×1, global colour table of 2
  0, 0, 0, 255, 255, 255, // black, white
  0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, // image descriptor
  2, 2, 0x44, 0x01, 0, // LZW minimum code size 2, one data block
  0x3B, // trailer
]);

/// A 2×2 24-bit BMP.
Uint8List _bmp() {
  final b = BytesBuilder();
  void u16(int v) => b.add([v & 0xff, v >> 8 & 0xff]);
  void u32(int v) =>
      b.add([v & 0xff, v >> 8 & 0xff, v >> 16 & 0xff, v >> 24 & 0xff]);
  const rowBytes = 8; // 2 px × 3 bytes, padded to 4
  b.add('BM'.codeUnits);
  u32(54 + rowBytes * 2);
  u32(0);
  u32(54);
  u32(40);
  u32(2);
  u32(2);
  u16(1);
  u16(24);
  u32(0);
  u32(rowBytes * 2);
  u32(2835);
  u32(2835);
  u32(0);
  u32(0);
  for (var row = 0; row < 2; row++) {
    b.add([0, 0, 255, 0, 255, 0, 0, 0]);
  }
  return b.toBytes();
}

/// A noisy PNG (hard to compress) of [size]×[size] pixels.
Future<Uint8List> _noisyPng(int size) async {
  final pixels = Uint8List(size * size * 4);
  var seed = 7;
  for (var i = 0; i < pixels.length; i++) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    pixels[i] = (i % 4 == 3) ? 255 : seed >> 16 & 0xff;
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: size,
    height: size,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<(int, int)> _size(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  return (image.width, image.height);
}

void main() {
  group('format from the bytes, not the name', () {
    test('known image signatures', () {
      expect(sniffImageType(_hex('ffd8ffe000104a464946')), 'image/jpeg');
      expect(sniffImageType(_hex('89504e470d0a1a0a0000')), 'image/png');
      expect(
        sniffImageType(
          Uint8List.fromList([
            ...'RIFF'.codeUnits,
            0,
            0,
            0,
            0,
            ...'WEBPVP8 '.codeUnits,
          ]),
        ),
        'image/webp',
      );
      expect(sniffImageType(_gif), 'image/gif');
      expect(sniffImageType(_bmp()), 'image/bmp');
      expect(
        sniffImageType(
          Uint8List.fromList([0, 0, 0, 24, ...'ftypheic'.codeUnits]),
        ),
        'image/heic',
      );
      expect(
        sniffImageType(
          Uint8List.fromList([0, 0, 0, 24, ...'ftypavif'.codeUnits]),
        ),
        'image/avif',
      );
      expect(sniffImageType(_hex('49492a00')), 'image/tiff');
    });

    test('not an image', () {
      expect(sniffImageType(Uint8List.fromList('%PDF-1.7'.codeUnits)), isNull);
      expect(sniffImageType(Uint8List(0)), isNull);
    });
  });

  group('prepared for upload', () {
    testWidgets('JPEG, PNG and WebP within the limit are kept as they are', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final png = await _noisyPng(8);
        final out = await prepareImageBytes(png, maxBytes: 1024 * 1024);
        expect(out.contentType, 'image/png');
        expect(out.bytes, same(png));
        expect(out.extension, 'png');
      });
    });

    testWidgets('GIF is converted to PNG', (tester) async {
      await tester.runAsync(() async {
        final out = await prepareImageBytes(_gif, maxBytes: 1024 * 1024);
        expect(out.contentType, 'image/png');
        expect(sniffImageType(out.bytes), 'image/png');
        expect(await _size(out.bytes), (1, 1));
      });
    });

    testWidgets('BMP is converted to PNG', (tester) async {
      await tester.runAsync(() async {
        final out = await prepareImageBytes(_bmp(), maxBytes: 1024 * 1024);
        expect(out.contentType, 'image/png');
        expect(await _size(out.bytes), (2, 2));
      });
    });

    testWidgets('a large image is scaled down to fit the bucket limit', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final big = await _noisyPng(400);
        const limit = 100 * 1024;
        expect(
          big.length,
          greaterThan(limit),
          reason: 'the test image is too big',
        );
        final out = await prepareImageBytes(big, maxBytes: limit);
        expect(out.bytes.length, lessThanOrEqualTo(limit));
        final (w, h) = await _size(out.bytes);
        expect(w, lessThan(400));
        expect(w, h, reason: 'the shape is kept');
      });
    });

    testWidgets('converted images are limited to the maximum size', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final big = await _noisyPng(200);
        final out = await prepareImageBytes(
          big,
          maxBytes: big.length - 1, // too big: must be converted
          maxDimension: 50,
        );
        final (w, h) = await _size(out.bytes);
        expect(w, lessThanOrEqualTo(50));
        expect(h, w);
      });
    });

    testWidgets('an image that cannot fit at any size is refused', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await expectLater(
          prepareImageBytes(await _noisyPng(64), maxBytes: 10),
          throwsA(isA<UnreadableImageException>()),
        );
      });
    });

    testWidgets('something that is not an image is refused clearly', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await expectLater(
          prepareImageBytes(
            Uint8List.fromList('%PDF-1.7 not an image'.codeUnits),
            maxBytes: 1024,
          ),
          throwsA(isA<UnreadableImageException>()),
        );
      });
    });
  });
}
