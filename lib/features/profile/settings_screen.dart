import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/config/app_config.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import '../../core/services/preferences.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../auth/auth_controller.dart';

const _languages = ['English', 'বাংলা (Bangla)'];

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _pickLanguage(BuildContext context, WidgetRef ref) async {
    final current = ref.read(languageProvider);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<String>(
          groupValue: current,
          onChanged: (v) => Navigator.pop(context, v),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final l in _languages)
                RadioListTile<String>(value: l, title: Text(l)),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !context.mounted) return;
    ref.read(languageProvider.notifier).set(chosen);
    if (chosen != 'English') {
      showInfo(
        context,
        'Saved. Bangla translations are not available yet, so the app '
        'stays in English for now.',
      );
    }
  }

  /// Backend mode: a reset code is emailed first, so a stolen unlocked
  /// phone alone is not enough to change the password.
  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    if (ref.isDemo) {
      context.push(AppRoutes.resetPassword);
      return;
    }
    final email = ref.read(currentUserProvider).email;
    final ok = await showConfirmDialog(
      context,
      title: 'Change password?',
      message:
          'We will email a 6-digit code to $email. After you set the new '
          'password you will sign in again.',
      confirmLabel: 'Send code',
      icon: LucideIcons.keyRound,
    );
    if (!ok || !context.mounted) return;
    final router = GoRouter.of(context);
    final sent = await runWithProgress(
      context,
      () async {
        try {
          await ref.read(authProvider.notifier).sendPasswordReset(email);
        } on AuthFailure catch (e) {
          throw BackendFailure(e.message);
        }
      },
      label: 'Sending code…',
      success: 'Code sent to $email',
    );
    if (sent) router.push(AppRoutes.resetPassword);
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in again to see your trips.',
      confirmLabel: 'Sign out',
      icon: LucideIcons.logOut,
    );
    if (!ok || !context.mounted) return;
    await ref.read(authProvider.notifier).signOut();
    if (context.mounted) context.go(AppRoutes.signIn);
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (ok != true || !context.mounted) return;
    final deleted = await runWithProgress(
      context,
      () => ref.read(authProvider.notifier).deleteAccount(),
      label: 'Deleting your account…',
      success: 'Your account was deleted',
    );
    if (deleted && context.mounted) context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final language = ref.watch(languageProvider);
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionHeader(title: 'Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(LucideIcons.smartphone, size: 16),
                  label: Text('System'),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(LucideIcons.sun, size: 16),
                  label: Text('Light'),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(LucideIcons.moon, size: 16),
                  label: Text('Dark'),
                ),
              ],
              selected: {mode},
              onSelectionChanged: (s) =>
                  ref.read(themeModeProvider.notifier).set(s.first),
            ),
          ),
          const SectionHeader(title: 'Preferences'),
          _Tile(
            icon: LucideIcons.bell,
            title: 'Notifications',
            subtitle: 'Choose what you get notified about',
            onTap: () => context.push(AppRoutes.notificationPrefs),
          ),
          _Tile(
            icon: LucideIcons.languages,
            title: 'Language',
            subtitle: language,
            onTap: () => _pickLanguage(context, ref),
          ),
          _Tile(
            icon: LucideIcons.banknote,
            title: 'Currency',
            subtitle: 'Bangladeshi Taka (৳)',
            onTap: () => showComingSoon(context, 'Multiple currencies'),
          ),
          const SectionHeader(title: 'Account & privacy'),
          _Tile(
            icon: LucideIcons.user,
            title: 'Edit profile',
            onTap: () => context.push(AppRoutes.editProfile),
          ),
          _Tile(
            icon: LucideIcons.keyRound,
            title: 'Change password',
            onTap: () => _changePassword(context, ref),
          ),
          _Tile(
            icon: LucideIcons.shield,
            title: 'Privacy policy',
            onTap: () => context.push(AppRoutes.privacy),
          ),
          _Tile(
            icon: LucideIcons.fileText,
            title: 'Terms of service',
            onTap: () => context.push(AppRoutes.terms),
          ),
          _Tile(
            icon: LucideIcons.download,
            title: 'Download my data',
            onTap: () => showComingSoon(context, 'Data export'),
          ),
          const SectionHeader(title: 'Support'),
          _Tile(
            icon: LucideIcons.lifeBuoy,
            title: 'Help & FAQ',
            onTap: () => context.push(AppRoutes.help),
          ),
          _Tile(
            icon: LucideIcons.info,
            title: 'About TripMate',
            onTap: () => context.push(AppRoutes.about),
          ),
          if (user.isSystemAdmin)
            _Tile(
              icon: LucideIcons.shieldCheck,
              title: 'Admin console',
              subtitle: 'Visible to system administrators only',
              onTap: () => context.push(AppRoutes.admin),
            ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: context.colors.error,
                side: BorderSide(color: context.colors.error),
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => _signOut(context, ref),
              icon: const Icon(LucideIcons.logOut, size: 18),
              label: const Text('Sign out'),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.colors.error,
              ),
              onPressed: () => _deleteAccount(context, ref),
              child: const Text('Delete account'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, size: 20, color: context.colors.primary),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(LucideIcons.chevronRight, size: 18),
      onTap: onTap,
    );
  }
}

/// Explains what deleting the account does and asks the user to type DELETE.
/// Pops `true` only when confirmed.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  static const confirmWord = 'DELETE';

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final danger = context.palette.negative;
    final ready = _text.text.trim() == DeleteAccountDialog.confirmWord;
    return AlertDialog(
      icon: Icon(LucideIcons.triangleAlert, color: danger),
      title: const Text('Delete account?', textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently deletes your TripMate account and cannot be '
              'undone.\n\n'
              '• Your profile, photo, bookings, saved places and notifications '
              'are deleted.\n'
              '• Trips only you are part of are deleted.\n'
              '• In trips with other people, your expenses, settlements and '
              'messages stay for their records and show as "Deleted user".\n'
              '• If you own a trip that other people are in, transfer it or '
              'delete it first.',
            ),
            const SizedBox(height: 16),
            Text(
              'Type ${DeleteAccountDialog.confirmWord} to confirm.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('delete-account-confirm'),
              controller: _text,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: DeleteAccountDialog.confirmWord,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: danger),
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          child: const Text('Delete account'),
        ),
      ],
    );
  }
}
