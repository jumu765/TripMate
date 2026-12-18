import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import '../auth/auth_controller.dart';

class _Slide {
  const _Slide({
    required this.title,
    required this.body,
    required this.icon,
    required this.colors,
    required this.chips,
  });

  final String title;
  final String body;
  final IconData icon;
  final List<Color> colors;
  final List<(IconData, String)> chips;
}

const _slides = [
  _Slide(
    title: 'Discover and organise trips',
    body:
        'Keep every trip in one place: dates, destination, budget and the '
        'people going. Find public trips you can ask to join.',
    icon: LucideIcons.compass,
    colors: [Color(0xFF0EA5E9), AppColors.primary],
    chips: [
      (LucideIcons.mapPin, "Cox's Bazar"),
      (LucideIcons.calendarDays, '5 days'),
      (LucideIcons.mountainSnow, 'Sajek Valley'),
    ],
  ),
  _Slide(
    title: 'Plan it together',
    body:
        'Invite friends, approve join requests and build a shared day-by-day '
        'itinerary everyone can follow.',
    icon: LucideIcons.users,
    colors: [Color(0xFF6366F1), Color(0xFF0EA5E9)],
    chips: [
      (LucideIcons.userPlus, 'Nadia joined'),
      (LucideIcons.clock, 'Sunrise hike 5:00'),
      (LucideIcons.shieldCheck, 'Admin'),
    ],
  ),
  _Slide(
    title: 'Split expenses easily',
    body:
        'Record who paid, split equally or by exact amounts, and see at a '
        'glance who owes whom. No more spreadsheet arguments.',
    icon: LucideIcons.handCoins,
    colors: [AppColors.accent, Color(0xFFDB2777)],
    chips: [
      (LucideIcons.receipt, '৳15,000 total'),
      (LucideIcons.users, '৳3,000 each'),
      (LucideIcons.circleCheck, 'All settled'),
    ],
  ),
];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  bool get _isLast => _page == _slides.length - 1;

  void _finish(String route) {
    ref.read(authProvider.notifier).completeOnboarding();
    context.go(route);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
              child: Row(
                children: [
                  const TripMateWordmark(size: 32),
                  const Spacer(),
                  if (!_isLast)
                    TextButton(
                      key: const Key('onboarding-skip'),
                      onPressed: () => _finish(AppRoutes.home),
                      child: const Text('Skip'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => _SlideView(slide: _slides[i]),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 26 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? context.colors.primary
                          : context.colors.outlineVariant,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
              child: _isLast
                  ? Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => _finish(AppRoutes.signUp),
                            child: const Text('Create an account'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () => _finish(AppRoutes.signIn),
                            child: const Text('I already have an account'),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          key: const Key('onboarding-browse'),
                          onPressed: () => _finish(AppRoutes.home),
                          child: const Text('Browse as a guest'),
                        ),
                      ],
                    )
                  : SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => _controller.nextPage(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOutCubic,
                        ),
                        child: const Text('Next'),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final art = (constraints.maxHeight * 0.55).clamp(180.0, 320.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const SizedBox(height: 16),
              SizedBox(
                height: art,
                width: art,
                child: _Illustration(slide: slide, size: art),
              ),
              const SizedBox(height: 28),
              Text(
                slide.title,
                textAlign: TextAlign.center,
                style: context.text.headlineMedium,
              ),
              const SizedBox(height: 12),
              Text(
                slide.body,
                textAlign: TextAlign.center,
                style: context.text.bodyLarge?.copyWith(
                  color: context.palette.muted,
                  height: 1.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Simple layered illustration: gradient disc, a central icon and floating
/// "chips" that hint at the feature.
class _Illustration extends StatelessWidget {
  const _Illustration({required this.slide, required this.size});
  final _Slide slide;
  final double size;

  @override
  Widget build(BuildContext context) {
    final positions = [
      const Alignment(-1, -0.55),
      const Alignment(1, -0.05),
      const Alignment(-0.85, 0.75),
    ];
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size * 0.92,
          height: size * 0.92,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: slide.colors.last.withValues(alpha: 0.08),
          ),
        ),
        Container(
          width: size * 0.62,
          height: size * 0.62,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: slide.colors,
            ),
            boxShadow: [
              BoxShadow(
                color: slide.colors.last.withValues(alpha: 0.35),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Icon(slide.icon, color: Colors.white, size: size * 0.24),
        ),
        for (var i = 0; i < slide.chips.length; i++)
          Align(
            alignment: positions[i],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(slide.chips[i].$1, size: 16, color: slide.colors.last),
                  const SizedBox(width: 6),
                  Text(
                    slide.chips[i].$2,
                    style: context.text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
