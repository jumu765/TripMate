import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import 'auth_controller.dart';
import 'widgets/auth_layout.dart';
import 'widgets/otp_code_field.dart';

/// Step 2 of sign-up: enter the 6-digit code Supabase emailed to the address
/// the user typed. The account only counts as signed in once Supabase has
/// confirmed the code and returned a session.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _code = TextEditingController();
  bool _loading = false;
  bool _resending = false;
  bool _verified = false;
  String? _error;

  /// Seconds left before "Resend code" is allowed. The first code was sent
  /// just before this screen opened, so the countdown starts right away.
  int _cooldown = AuthController.resendCooldown.inSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCooldown(AuthController.resendCooldown);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown(Duration d) {
    _timer?.cancel();
    setState(() => _cooldown = d.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    if (_loading || _verified) return; // no repeated requests
    final code = _code.text;
    if (code.isEmpty) {
      setState(() => _error = 'Enter the 6-digit code from the email.');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'The code has 6 digits. Check and try again.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).verifyEmail(code);
      if (!mounted) return;
      setState(() => _verified = true);
      showSuccess(context, 'Email verified. Welcome to TripMate!');
      // Brief success state, then onboarding (profile setup → dashboard).
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) context.go(AppRoutes.profileSetup);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      _code.clear();
      setState(() => _error = e.message);
      if (e.retryAfter != null) _startCooldown(e.retryAfter!);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    if (_resending || _cooldown > 0) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).resendVerification();
      if (!mounted) return;
      _code.clear();
      _startCooldown(AuthController.resendCooldown);
      showInfo(
        context,
        ref.isDemo
            ? 'Demo mode: no email is sent.'
            : 'A new code is on its way. Earlier codes no longer work.',
      );
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.retryAfter != null) _startCooldown(e.retryAfter!);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _changeEmail() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Use a different email?',
      message:
          'You will go back to the sign-up form. The code sent to this '
          'address will stop being useful.',
      confirmLabel: 'Change email',
      cancelLabel: 'Stay here',
    );
    if (!ok || !mounted) return;
    final auth = ref.read(authProvider.notifier);
    final name = auth.pendingName;
    final email = ref.read(authProvider).pendingEmail;
    await auth.cancelVerification();
    if (!mounted) return;
    context.go(AppRoutes.signUp, extra: {'name': ?name, 'email': ?email});
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(authProvider).pendingEmail;
    final busy = _loading || _verified;
    return AuthLayout(
      icon: _verified ? LucideIcons.circleCheck : LucideIcons.mailCheck,
      title: 'Verify Your Email',
      subtitle: "We've sent a 6-digit verification code to your email.",
      children: [
        const MockDataBanner(
          margin: EdgeInsets.only(bottom: 20),
          message:
              'Demo mode: no email is sent, so this step is skipped. Real '
              'accounts must enter the code emailed to them.',
        ),
        if (pending != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
              children: [
                Icon(LucideIcons.mail, size: 18, color: context.palette.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sent to ${maskEmail(pending)}',
                    key: const Key('masked-email'),
                    style: context.text.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: InlineError(
              'We lost track of which email to verify. Sign in with your '
              'email and password and we will send a new code.',
            ),
          ),
        OtpCodeField(
          controller: _code,
          enabled: !busy && pending != null,
          hasError: _error != null,
          onCompleted: (_) => _verify(),
        ),
        const SizedBox(height: 10),
        Text(
          'The code expires after 1 hour. Check your spam folder if you '
          'cannot find it.',
          style: context.text.bodySmall?.copyWith(color: context.palette.muted),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          InlineError(_error!),
        ],
        if (_verified) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                LucideIcons.circleCheck,
                size: 18,
                color: context.palette.positive,
              ),
              const SizedBox(width: 8),
              Text(
                'Email verified',
                style: context.text.labelLarge?.copyWith(
                  color: context.palette.positive,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        LoadingButton(
          label: 'Verify Email',
          loading: busy,
          onPressed: pending == null ? null : _verify,
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton.icon(
            key: const Key('resend-code'),
            onPressed: (_resending || _cooldown > 0 || busy) ? null : _resend,
            icon: _resending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.refreshCw, size: 16),
            label: Text(
              _cooldown > 0 ? 'Resend code in ${_cooldown}s' : 'Resend code',
            ),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: busy ? null : _changeEmail,
            child: const Text('Change email'),
          ),
        ),
      ],
    );
  }
}
