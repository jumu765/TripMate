import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/brand.dart';
import 'auth_controller.dart';
import 'auth_return.dart';

/// Shows [child] to signed-in users and a friendly sign-in panel to guests.
/// Used for the account tabs (My Trips, Expenses, Profile) so guests can
/// still move around the bottom navigation without being bounced.
class GuestGate extends ConsumerWidget {
  const GuestGate({
    super.key,
    required this.child,
    required this.icon,
    required this.title,
    required this.message,
    this.showInfoLinks = false,
  });

  final Widget child;
  final IconData icon;
  final String title;
  final String message;

  /// Adds Help, About, Privacy and Terms (for the Profile tab).
  final bool showInfoLinks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authProvider.select((a) => a.isSignedIn))) return child;
    return Scaffold(
      key: const Key('guest-gate'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          children: [
            Icon(icon, size: 44, color: context.colors.primary),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.text.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 24),
            const GuestAuthButtons(expanded: true),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => context.go(AppRoutes.explore),
              icon: const Icon(LucideIcons.compass, size: 18),
              label: const Text('Keep browsing public tours'),
            ),
            if (showInfoLinks) ...[
              const SizedBox(height: 24),
              const Divider(),
              for (final (icon, label, path) in [
                (LucideIcons.lifeBuoy, 'Help & support', AppRoutes.help),
                (LucideIcons.info, 'About TripMate', AppRoutes.about),
                (LucideIcons.shieldCheck, 'Privacy policy', AppRoutes.privacy),
                (LucideIcons.fileText, 'Terms of use', AppRoutes.terms),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () => context.push(path),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Log in" and "Sign up" for guests. Hidden for signed-in users.
class GuestAuthButtons extends ConsumerWidget {
  const GuestAuthButtons({super.key, this.expanded = false});

  /// Full-width buttons stacked (panels) instead of a compact row (headers).
  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authProvider.select((a) => a.isSignedIn))) {
      return const SizedBox.shrink();
    }
    // A plain visit to sign-in returns to the page the guest was on.
    void open(String route) {
      ref
          .read(authReturnProvider)
          .remember(
            currentLocation(context),
            'Log in or create an account to plan trips, book tours and '
            'split expenses.',
          );
      context.push(route);
    }

    final login = OutlinedButton(
      key: const Key('guest-login'),
      onPressed: () => open(AppRoutes.signIn),
      child: const Text('Log in'),
    );
    final signup = FilledButton(
      key: const Key('guest-signup'),
      onPressed: () => open(AppRoutes.signUp),
      child: const Text('Sign up'),
    );
    if (expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [signup, const SizedBox(height: 10), login],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          key: const Key('guest-login'),
          onPressed: () => open(AppRoutes.signIn),
          child: const Text('Log in'),
        ),
        const SizedBox(width: 4),
        FilledButton(
          key: const Key('guest-signup'),
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          onPressed: () => open(AppRoutes.signUp),
          child: const Text('Sign up'),
        ),
      ],
    );
  }
}

/// The TripMate wordmark with Log in / Sign up, for guest page headers.
class GuestHeader extends StatelessWidget {
  const GuestHeader({super.key});

  @override
  Widget build(BuildContext context) {
    // The wordmark shrinks on narrow phones so the buttons always fit.
    return const Row(
      key: Key('guest-header'),
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: TripMateWordmark(size: 30),
            ),
          ),
        ),
        SizedBox(width: 8),
        GuestAuthButtons(),
      ],
    );
  }
}

/// On the sign-in and sign-up screens: why an account is needed, e.g.
/// "Please log in or create an account to book this tour."
class SignInReasonBanner extends ConsumerWidget {
  const SignInReasonBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reason = ref.read(authReturnProvider).reason;
    if (reason == null) return const SizedBox.shrink();
    return Container(
      key: const Key('sign-in-reason'),
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.lock, size: 18, color: context.colors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(reason, style: context.text.bodyMedium)),
        ],
      ),
    );
  }
}

/// "Continue browsing as a guest": leaves the sign-in or sign-up screen
/// without an account, back to where the guest was (or Home).
class ContinueAsGuestButton extends ConsumerWidget {
  const ContinueAsGuestButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: TextButton.icon(
        key: const Key('continue-as-guest'),
        onPressed: () {
          final back = ref.read(authReturnProvider).take();
          if (context.canPop()) {
            context.pop();
          } else if (back != null &&
              AppRoutes.isGuestPath(Uri.parse(back).path)) {
            context.go(back);
          } else {
            context.go(AppRoutes.home);
          }
        },
        icon: const Icon(LucideIcons.compass, size: 18),
        label: const Text('Continue browsing as a guest'),
      ),
    );
  }
}
