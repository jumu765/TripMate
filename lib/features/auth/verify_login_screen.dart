import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import 'auth_controller.dart';
import 'auth_return.dart';
import 'widgets/auth_layout.dart';
import 'widgets/otp_code_field.dart';

/// Step 2 of signing in: the 6-digit code emailed to the account's
/// registered address. The server made and emailed the code and is the only
/// one that checks it; this screen only sends what the user types.
class VerifyLoginScreen extends ConsumerStatefulWidget {
  const VerifyLoginScreen({super.key});

  @override
  ConsumerState<VerifyLoginScreen> createState() => _VerifyLoginScreenState();
}

class _VerifyLoginScreenState extends ConsumerState<VerifyLoginScreen> {
  final _code = TextEditingController();
  bool _loading = false;
  bool _resending = false;
  bool _verified = false;
  bool _needsNewCode = false;
  String? _error;

  /// Seconds before "Resend code" is allowed. The first code was requested
  /// just before this screen opened, so the countdown starts right away.
  int _cooldown = AuthController.resendCooldown.inSeconds;

  /// Seconds before the current code expires (from the server's answer).
  int? _expiresIn;
  Timer? _timer;

  AuthController get _auth => ref.read(authProvider.notifier);

  @override
  void initState() {
    super.initState();
    final issue = _auth.loginCodeIssue;
    _error = issue?.message;
    _startCooldown(issue?.retryAfter ?? AuthController.resendCooldown);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  int? _secondsLeft() {
    final at = _auth.loginCodeExpiresAt;
    if (at == null) return null;
    final s = at.difference(DateTime.now()).inSeconds;
    return s < 0 ? 0 : s;
  }

  void _startCooldown(Duration d) {
    _timer?.cancel();
    setState(() {
      _cooldown = d.inSeconds;
      _expiresIn = _secondsLeft();
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {
        if (_cooldown > 0) _cooldown--;
        _expiresIn = _secondsLeft();
      });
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
      await _auth.verifyLogin(code);
      if (!mounted) return;
      setState(() => _verified = true);
      showSuccess(context, 'Email verified. Welcome back!');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      // Back to what the user was doing (e.g. the tour's booking form).
      if (mounted) goAfterSignIn(context, ref.read(authReturnProvider));
    } on AuthFailure catch (e) {
      if (!mounted) return;
      _code.clear();
      setState(() {
        _error = e.message;
        _needsNewCode = e.needsNewCode;
      });
      if (e.signInAgain) context.go(AppRoutes.signIn);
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
      await _auth.resendLoginCode();
      if (!mounted) return;
      _code.clear();
      setState(() => _needsNewCode = false);
      _startCooldown(AuthController.resendCooldown);
      if (ref.read(authProvider).isSignedIn) {
        // The server says this sign-in is already verified.
        goAfterSignIn(context, ref.read(authReturnProvider));
        return;
      }
      showInfo(
        context,
        'A new code is on its way. Earlier codes no longer work.',
      );
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.retryAfter != null) _startCooldown(e.retryAfter!);
      if (e.signInAgain) context.go(AppRoutes.signIn);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _useAnotherAccount() async {
    await _auth.cancelLogin();
    if (mounted) context.go(AppRoutes.signIn);
  }

  String _expiryText() {
    final s = _expiresIn;
    if (s == null) {
      return 'The code expires 5 minutes after it was sent and works once.';
    }
    if (s == 0) return 'This code has expired. Request a new code.';
    final m = s ~/ 60;
    final r = (s % 60).toString().padLeft(2, '0');
    return 'Code expires in $m:$r. Check your spam folder if you cannot '
        'find the email.';
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authProvider).loginEmail;
    final busy = _loading || _verified;
    final expired = _expiresIn == 0;
    return PopScope(
      // Leaving this screen ends the half-finished sign-in on the server.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) _useAnotherAccount();
      },
      child: AuthLayout(
        icon: _verified ? LucideIcons.circleCheck : LucideIcons.shieldCheck,
        title: 'Verify Your Email',
        subtitle:
            "We've sent a 6-digit verification code to your registered email "
            'address. Please enter the code to continue.',
        showBack: false,
        children: [
          if (email != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.mail,
                    size: 18,
                    color: context.palette.muted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sent to ${maskEmail(email)}',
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
                'This sign-in has ended. Sign in again with your email and '
                'password to get a new code.',
              ),
            ),
          OtpCodeField(
            controller: _code,
            enabled: !busy && email != null,
            hasError: _error != null,
            onCompleted: (_) => _verify(),
          ),
          const SizedBox(height: 10),
          Text(
            _expiryText(),
            key: const Key('code-expiry'),
            style: context.text.bodySmall?.copyWith(
              color: expired ? context.colors.error : context.palette.muted,
            ),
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
            label: 'Verify',
            loading: busy,
            onPressed: (email == null || _needsNewCode || expired)
                ? null
                : _verify,
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton.icon(
              key: const Key('resend-code'),
              onPressed: (_resending || _cooldown > 0 || busy || email == null)
                  ? null
                  : _resend,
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
              key: const Key('use-another-account'),
              onPressed: busy ? null : _useAnotherAccount,
              child: Text(
                email == null ? 'Back to sign in' : 'Use a different account',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
