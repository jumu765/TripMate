import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import 'auth_controller.dart';
import 'widgets/auth_layout.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _done = false;
  int _strength = 0;
  String? _error;

  /// "Send a new code" stays disabled while Supabase would refuse it.
  int _cooldown = AuthController.resendCooldown.inSeconds;
  bool _resending = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCooldown(AuthController.resendCooldown);
  }

  void _startCooldown(Duration d) {
    _timer?.cancel();
    _cooldown = d.inSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _resend() async {
    final email = ref.read(authProvider).recoveryEmail;
    if (email == null || _resending || _cooldown > 0) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).sendPasswordReset(email);
      if (!mounted) return;
      _code.clear();
      setState(() => _startCooldown(AuthController.resendCooldown));
      showInfo(context, 'A new reset code is on its way.');
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      if (e.retryAfter != null) setState(() => _startCooldown(e.retryAfter!));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Backend mode asks for the code from the reset email, unless it was
  /// already accepted on an earlier attempt.
  bool get _needsCode =>
      !ref.isDemo && !ref.read(authProvider.notifier).recoveryCodeAccepted;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate() || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(authProvider.notifier)
          .resetPassword(_password.text, code: _code.text);
      if (!mounted) return;
      setState(() => _done = true);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return AuthLayout(
        icon: LucideIcons.circleCheck,
        title: 'Password updated',
        subtitle: ref.isDemo
            ? 'Demo mode: the new password was not saved anywhere. In the '
                  'real app you would now sign in with it.'
            : 'Your password was changed. Sign in with the new password.',
        showBack: false,
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => context.go(AppRoutes.signIn),
              child: const Text('Back to sign in'),
            ),
          ),
        ],
      );
    }

    return AuthLayout(
      icon: LucideIcons.lock,
      title: 'Set a new password',
      subtitle: _needsCode && ref.watch(authProvider).recoveryEmail != null
          ? 'Enter the 6-digit code we sent to '
                '${maskEmail(ref.watch(authProvider).recoveryEmail!)}, then '
                'choose a new password.'
          : 'Choose a strong password you have not used before.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_needsCode) ...[
                TextFormField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      RegExp(r'^\d{6}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'Enter the 6-digit code from the email',
                  decoration: const InputDecoration(
                    labelText: 'Reset code',
                    counterText: '',
                    prefixIcon: Icon(LucideIcons.keyRound, size: 20),
                  ),
                ),
                if (ref.watch(authProvider).recoveryEmail != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: (_resending || _cooldown > 0) ? null : _resend,
                      child: Text(
                        _cooldown > 0
                            ? 'Send a new code in ${_cooldown}s'
                            : 'Send a new code',
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
              ],
              PasswordField(
                controller: _password,
                label: 'New password',
                textInputAction: TextInputAction.next,
                validator: Validators.password,
                onChanged: (v) =>
                    setState(() => _strength = passwordStrength(v)),
              ),
              if (_password.text.isNotEmpty)
                PasswordStrengthBar(score: _strength),
              const SizedBox(height: 14),
              PasswordField(
                controller: _confirm,
                label: 'Confirm new password',
                validator: (v) =>
                    v != _password.text ? 'Passwords do not match' : null,
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'At least 8 characters, with letters and numbers.',
          style: context.text.bodySmall?.copyWith(color: context.palette.muted),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          InlineError(_error!),
        ],
        const SizedBox(height: 20),
        LoadingButton(
          label: 'Update password',
          loading: _loading,
          onPressed: _submit,
        ),
      ],
    );
  }
}
