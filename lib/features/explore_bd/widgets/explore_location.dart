import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../data/explore_models.dart';
import '../explore_strings.dart';

/// Opens [url] outside the app (browser or maps app).
Future<void> openExternal(BuildContext context, String url) async {
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false);
  if (!ok && context.mounted) showError(context, "Couldn't open the link.");
}

/// Google Maps search URL for a point (works in browsers and the Maps app).
String mapsUrl(GeoPoint p) =>
    'https://www.google.com/maps/search/?api=1&query='
    '${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';

/// "24.8949° N, 91.8687° E"
String formatCoordinates(GeoPoint p) =>
    '${p.latitude.abs().toStringAsFixed(4)}° ${p.latitude >= 0 ? 'N' : 'S'}, '
    '${p.longitude.abs().toStringAsFixed(4)}° ${p.longitude >= 0 ? 'E' : 'W'}';

/// Where a place is: a locator plot, coordinates and an Open in Maps button.
class ExploreLocationPanel extends StatelessWidget {
  const ExploreLocationPanel({
    super.key,
    required this.name,
    required this.point,
    this.others = const [],
    this.lang = ExploreLang.en,
  });

  final String name;
  final ExploreLang lang;
  final GeoPoint? point;

  /// Other destinations, drawn faintly for context.
  final List<GeoPoint> others;

  @override
  Widget build(BuildContext context) {
    final s = ExploreStrings.of(lang);
    final p = point;
    if (p == null) {
      return Text(
        s.noCoordinates(name),
        key: const Key('explore-no-coordinates'),
        style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Container(
            height: 190,
            color: context.colors.surfaceContainerHighest.withValues(
              alpha: 0.6,
            ),
            child: CustomPaint(
              key: const Key('explore-locator'),
              painter: _LocatorPainter(
                point: p,
                others: others,
                dot: AppColors.accent,
                faint: context.palette.muted.withValues(alpha: 0.45),
                grid: context.colors.outlineVariant.withValues(alpha: 0.6),
              ),
              child: Semantics(
                label: s.positionOf(name),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          lang == ExploreLang.bn
              ? '${s.positionCaption} এটি দিকনির্দেশনার মানচিত্র নয়।'
              : 'Position within Bangladesh (other guide destinations shown in '
                    'grey). Not a navigation map.',
          style: context.text.labelSmall?.copyWith(
            color: context.palette.muted,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              LucideIcons.locateFixed,
              size: 18,
              color: context.colors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SelectableText(
                formatCoordinates(p),
                key: const Key('explore-coordinates'),
                style: context.text.bodyMedium,
              ),
            ),
            IconButton(
              tooltip: s.copyCoordinates,
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(text: '${p.latitude}, ${p.longitude}'),
                );
                showInfo(context, s.coordinatesCopied);
              },
              icon: const Icon(LucideIcons.copy, size: 18),
            ),
          ],
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          key: const Key('explore-open-maps'),
          onPressed: () => openExternal(context, mapsUrl(p)),
          icon: const Icon(LucideIcons.externalLink, size: 18),
          label: Text(s.openInMaps),
        ),
      ],
    );
  }
}

class _LocatorPainter extends CustomPainter {
  _LocatorPainter({
    required this.point,
    required this.others,
    required this.dot,
    required this.faint,
    required this.grid,
  });

  final GeoPoint point;
  final List<GeoPoint> others;
  final Color dot, faint, grid;

  // Bangladesh's extent with a small margin.
  static const _minLat = 20.5, _maxLat = 26.7, _minLng = 88.0, _maxLng = 92.7;

  @override
  void paint(Canvas canvas, Size size) {
    // Keep the aspect ratio of the area (longitude shrinks by cos(lat)).
    const ratio = (_maxLng - _minLng) * 0.915 / (_maxLat - _minLat);
    final h = size.height - 24;
    final w = h * ratio;
    final left = (size.width - w) / 2;
    const top = 12.0;
    Offset at(GeoPoint p) => Offset(
      left + (p.longitude - _minLng) / (_maxLng - _minLng) * w,
      top + (_maxLat - p.latitude) / (_maxLat - _minLat) * h,
    );

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var lat = 21; lat <= 26; lat++) {
      final y = at(GeoPoint(lat.toDouble(), _minLng)).dy;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), gridPaint);
    }
    for (var lng = 89; lng <= 92; lng++) {
      final x = at(GeoPoint(_minLat, lng.toDouble())).dx;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), gridPaint);
    }
    final faintPaint = Paint()..color = faint;
    for (final o in others) {
      canvas.drawCircle(at(o), 3, faintPaint);
    }
    final c = at(point);
    canvas.drawCircle(c, 14, Paint()..color = dot.withValues(alpha: 0.2));
    canvas.drawCircle(c, 6, Paint()..color = dot);
    canvas.drawCircle(
      c,
      6,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_LocatorPainter old) =>
      old.point != point || old.dot != dot || old.faint != faint;
}

/// A tappable credit / source line that opens its URL.
class ExploreLinkRow extends StatelessWidget {
  const ExploreLinkRow({
    super.key,
    required this.icon,
    required this.label,
    required this.url,
  });

  final IconData icon;
  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => openExternal(context, url),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 15, color: context.palette.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: context.text.bodySmall)),
            Icon(
              LucideIcons.externalLink,
              size: 13,
              color: context.palette.muted,
            ),
          ],
        ),
      ),
    );
  }
}
