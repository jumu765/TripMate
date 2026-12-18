import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/models/trip.dart';
import '../theme/app_colors.dart';
import '../utils/image_source.dart';

/// A trip's cover: the picked photo if there is one, otherwise an
/// illustrated landscape drawn to match the trip's category.
class TripCover extends StatelessWidget {
  const TripCover({
    super.key,
    required this.trip,
    this.height = 160,
    this.borderRadius = BorderRadius.zero,
    this.child,
    this.showScrim = true,
  });

  final Trip trip;
  final double height;
  final BorderRadius borderRadius;
  final Widget? child;
  final bool showScrim;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CoverArt(
              category: trip.category,
              style: trip.coverStyle,
              imagePath: trip.coverImagePath,
            ),
            if (showScrim)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x8C000000)],
                    stops: [0.35, 1],
                  ),
                ),
              ),
            ?child,
          ],
        ),
      ),
    );
  }
}

/// The cover artwork alone (used by [TripCover] and the cover picker).
class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.category,
    required this.style,
    this.imagePath,
  });

  final TripCategory category;
  final int style;
  final String? imagePath;

  @override
  Widget build(BuildContext context) {
    final colors =
        AppColors.coverGradients[style % AppColors.coverGradients.length];
    final art = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: CustomPaint(painter: _SceneryPainter(category)),
    );
    if (imagePath == null) return art;
    return imageFor(
      imagePath!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => art,
    );
  }
}

class _SceneryPainter extends CustomPainter {
  _SceneryPainter(this.category);
  final TripCategory category;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final white = Paint()..color = const Color(0x33FFFFFF);
    final whiteSoft = Paint()..color = const Color(0x1FFFFFFF);
    final whiteStrong = Paint()..color = const Color(0x4DFFFFFF);

    // Sun
    canvas.drawCircle(Offset(w * 0.78, h * 0.3), h * 0.16, whiteStrong);
    canvas.drawCircle(Offset(w * 0.78, h * 0.3), h * 0.26, whiteSoft);

    switch (category) {
      case TripCategory.beach:
      case TripCategory.adventure:
        _waves(canvas, size, h * 0.62, 10, whiteSoft);
        _waves(canvas, size, h * 0.72, 8, white);
        _waves(canvas, size, h * 0.84, 6, whiteStrong);
        if (category == TripCategory.adventure) {
          _sail(canvas, Offset(w * 0.25, h * 0.66), h * 0.22, whiteStrong);
        }
      case TripCategory.mountain:
        _mountains(canvas, size, h * 0.42, 3, whiteSoft);
        _mountains(canvas, size, h * 0.58, 4, white);
        _hill(canvas, size, h * 0.82, whiteStrong);
      case TripCategory.forest:
        _hill(canvas, size, h * 0.66, whiteSoft);
        _trees(canvas, size, h * 0.78, white);
        _hill(canvas, size, h * 0.88, whiteStrong);
      case TripCategory.city:
      case TripCategory.cultural:
        _skyline(canvas, size, category == TripCategory.cultural, white);
        _hill(canvas, size, h * 0.9, whiteStrong);
    }
  }

  void _waves(Canvas c, Size s, double y, double amp, Paint p) {
    final path = Path()..moveTo(0, y);
    for (double x = 0; x <= s.width; x += 4) {
      path.lineTo(x, y + math.sin(x / s.width * math.pi * 4) * amp);
    }
    path
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    c.drawPath(path, p);
  }

  void _mountains(Canvas c, Size s, double baseY, int peaks, Paint p) {
    final path = Path()..moveTo(0, s.height);
    final step = s.width / peaks;
    for (var i = 0; i < peaks; i++) {
      final x = i * step;
      path
        ..lineTo(x, baseY + 30)
        ..lineTo(x + step / 2, baseY - (i.isEven ? 20 : 0))
        ..lineTo(x + step, baseY + 30);
    }
    path
      ..lineTo(s.width, s.height)
      ..close();
    c.drawPath(path, p);
  }

  void _hill(Canvas c, Size s, double y, Paint p) {
    final path = Path()
      ..moveTo(0, y)
      ..quadraticBezierTo(s.width * 0.3, y - 26, s.width * 0.6, y - 6)
      ..quadraticBezierTo(s.width * 0.85, y + 8, s.width, y - 12)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    c.drawPath(path, p);
  }

  void _trees(Canvas c, Size s, double baseY, Paint p) {
    const count = 9;
    for (var i = 0; i < count; i++) {
      final x = s.width * (i + 0.5) / count;
      final th = 28.0 + (i % 3) * 10;
      final path = Path()
        ..moveTo(x, baseY - th)
        ..lineTo(x - th * 0.32, baseY)
        ..lineTo(x + th * 0.32, baseY)
        ..close();
      c.drawPath(path, p);
    }
  }

  void _sail(Canvas c, Offset base, double size, Paint p) {
    final path = Path()
      ..moveTo(base.dx, base.dy - size)
      ..lineTo(base.dx + size * 0.6, base.dy)
      ..lineTo(base.dx, base.dy)
      ..close()
      ..moveTo(base.dx - size * 0.5, base.dy + 4)
      ..lineTo(base.dx + size * 0.7, base.dy + 4)
      ..lineTo(base.dx + size * 0.5, base.dy + 14)
      ..lineTo(base.dx - size * 0.35, base.dy + 14)
      ..close();
    c.drawPath(path, p);
  }

  void _skyline(Canvas c, Size s, bool domes, Paint p) {
    final rnd = math.Random(domes ? 7 : 3);
    var x = 0.0;
    final base = s.height * 0.86;
    while (x < s.width) {
      final bw = 18.0 + rnd.nextInt(26);
      final bh = 30.0 + rnd.nextInt((s.height * 0.4).round());
      c.drawRect(Rect.fromLTWH(x, base - bh, bw - 3, bh), p);
      if (domes && rnd.nextBool()) {
        c.drawCircle(Offset(x + (bw - 3) / 2, base - bh), (bw - 3) / 2, p);
      }
      x += bw;
    }
  }

  @override
  bool shouldRepaint(_SceneryPainter old) => old.category != category;
}
