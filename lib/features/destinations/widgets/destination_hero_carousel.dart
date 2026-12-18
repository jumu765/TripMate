import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/destination.dart';
import 'destination_image.dart';

/// Full-width, auto-sliding carousel of featured destinations.
///
/// - Advances every [interval] and loops forever (the page index is
///   unbounded and wrapped with `%`).
/// - Swipe, arrows and dot indicators move it by hand. Any touch pauses
///   auto-sliding; it resumes [interval] after the last interaction.
/// - Pauses while the screen is covered (TickerMode) and, when the system
///   asks to reduce motion, changes slides without animating.
/// - Owns its timer and PageController and disposes both.
class DestinationHeroCarousel extends StatefulWidget {
  const DestinationHeroCarousel({
    super.key,
    required this.destinations,
    required this.onExplore,
    this.interval = const Duration(milliseconds: 4500),
    this.autoPlay = true,
  });

  final List<FeaturedDestination> destinations;
  final ValueChanged<FeaturedDestination> onExplore;
  final Duration interval;
  final bool autoPlay;

  @override
  State<DestinationHeroCarousel> createState() =>
      DestinationHeroCarouselState();
}

class DestinationHeroCarouselState extends State<DestinationHeroCarousel> {
  /// Start far from 0 so the user can swipe backwards from the first slide.
  static const _origin = 6000;
  static const _slide = Duration(milliseconds: 650);

  late final PageController _controller = PageController(initialPage: _origin);
  Timer? _timer;
  int _page = _origin;
  bool _touching = false;

  /// True only while a user drag (not our own animation) is scrolling.
  bool _dragging = false;

  int get _count => widget.destinations.length;

  /// The destination shown now (0-based).
  int get currentIndex => _page % _count;

  /// Whether the auto-slide timer is running (for tests).
  bool get isAutoPlaying => _timer?.isActive ?? false;

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(DestinationHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.interval != widget.interval ||
        oldWidget.autoPlay != widget.autoPlay) {
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (!widget.autoPlay || _count < 2) return;
    _timer = Timer.periodic(widget.interval, (_) => _tick());
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
  }

  void _tick() {
    if (!mounted || _touching || !_controller.hasClients) return;
    // Do not move while another screen covers this one.
    if (!TickerMode.valuesOf(context).enabled) return;
    _goTo(_page + 1);
  }

  void _goTo(int page) {
    if (!_controller.hasClients) return;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(
        page,
        duration: _slide,
        curve: Curves.easeInOutCubic,
      );
    }
  }

  /// Manual navigation: move, then restart the countdown.
  void _manual(int page) {
    _goTo(page);
    _restartTimer();
  }

  void _toIndex(int index) {
    final delta = index - currentIndex;
    if (delta != 0) _manual(_page + delta);
  }

  void _onPageChanged(int page) {
    setState(() => _page = page);
    // Decode the next photo ahead of time so it appears instantly.
    final next = widget.destinations[(page + 1) % _count];
    precacheImage(AssetImage(next.imageAsset), context);
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _dragging = true;
      _pause();
    } else if (n is ScrollEndNotification && _dragging) {
      // Only a finished swipe restarts the countdown; the end of an
      // automatic or button-driven slide must not delay the next one.
      _dragging = false;
      if (!_touching) _restartTimer();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (_count == 0) return const SizedBox.shrink();
    final width = MediaQuery.sizeOf(context).width;
    // Landscape card: ~16:10 on phones, capped on tablets.
    final height = ((width - 40) * 0.74).clamp(250.0, 380.0);
    final d = widget.destinations[currentIndex];

    return Semantics(
      container: true,
      label: 'Featured destinations',
      child: SizedBox(
        height: height,
        child: Listener(
          // Any touch pauses; lifting the finger starts a fresh countdown.
          onPointerDown: (_) {
            _touching = true;
            _pause();
          },
          onPointerUp: (_) {
            _touching = false;
            _restartTimer();
          },
          onPointerCancel: (_) {
            _touching = false;
            _restartTimer();
          },
          child: Stack(
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: PageView.builder(
                  key: const Key('destination-carousel'),
                  controller: _controller,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, page) {
                    final dest = widget.destinations[page % _count];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _Slide(
                        destination: dest,
                        index: page % _count,
                        count: _count,
                        onExplore: () => widget.onExplore(dest),
                      ),
                    );
                  },
                ),
              ),
              // Previous / next, level with the Explore button.
              Positioned(
                right: 32,
                bottom: 40,
                child: Row(
                  children: [
                    _ArrowButton(
                      key: const Key('carousel-previous'),
                      icon: LucideIcons.chevronLeft,
                      tooltip: 'Previous destination',
                      onPressed: () => _manual(_page - 1),
                    ),
                    const SizedBox(width: 8),
                    _ArrowButton(
                      key: const Key('carousel-next'),
                      icon: LucideIcons.chevronRight,
                      tooltip: 'Next destination',
                      onPressed: () => _manual(_page + 1),
                    ),
                  ],
                ),
              ),
              // Position counter, e.g. 01 / 06.
              Positioned(
                top: 14,
                right: 34,
                child: _Counter(index: currentIndex, count: _count),
              ),
              // Dot indicators.
              Positioned(
                left: 0,
                right: 0,
                bottom: 14,
                child: _Dots(
                  count: _count,
                  index: currentIndex,
                  names: [for (final x in widget.destinations) x.name],
                  onTap: _toIndex,
                ),
              ),
              // Announce slide changes to screen readers.
              Semantics(
                liveRegion: true,
                child: SizedBox.shrink(
                  child: Text(
                    '${d.name}, ${currentIndex + 1} of $_count',
                    style: const TextStyle(fontSize: 0),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Slide extends StatelessWidget {
  const _Slide({
    required this.destination,
    required this.index,
    required this.count,
    required this.onExplore,
  });

  final FeaturedDestination destination;
  final int index;
  final int count;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.45 : 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'destination-${destination.id}',
              child: DestinationImage(destination: destination),
            ),
            // Dark gradient so white text stays readable on any photo.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.35, 1],
                  colors: [
                    Color(0x33000000),
                    Color(0x00000000),
                    Color(0xD9000000),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _FeaturedLabel(),
                  // The text block sits at the bottom and gives up tagline
                  // lines first when space is short (small phones, large
                  // system font sizes) instead of overflowing.
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                LucideIcons.mapPin,
                                size: 14,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  destination.location,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.labelMedium?.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            destination.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.headlineMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Flexible(
                            child: Text(
                              destination.tagline,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyMedium?.copyWith(
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            key: Key('explore-${destination.id}'),
                            onPressed: onExplore,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black87,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                            ),
                            icon: const Icon(LucideIcons.compass, size: 18),
                            label: const Text('Explore Destination'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturedLabel extends StatelessWidget {
  const _FeaturedLabel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'FEATURED DESTINATION',
        style: context.text.labelSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({required this.index, required this.count});
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text.rich(
        key: const Key('carousel-counter'),
        TextSpan(
          children: [
            TextSpan(
              text: two(index + 1),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(
              text: ' / ${two(count)}',
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
        style: context.text.labelMedium?.copyWith(
          color: Colors.white,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({
    required this.count,
    required this.index,
    required this.names,
    required this.onTap,
  });

  final int count;
  final int index;
  final List<String> names;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          Semantics(
            button: true,
            selected: i == index,
            label: 'Show ${names[i]}',
            child: GestureDetector(
              key: Key('carousel-dot-$i'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              // 24 px tall touch target around a small dot.
              child: SizedBox(
                height: 24,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == index ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == index
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.28),
        foregroundColor: Colors.white,
        minimumSize: const Size(36, 36),
        fixedSize: const Size(36, 36),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(icon, size: 20),
    );
  }
}
