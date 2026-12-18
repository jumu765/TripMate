import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import 'auth_controller.dart';
import 'widgets/auth_layout.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate() || _loading) return;
    setState(() => _loading = true);
    try {
      await ref.read(authProvider.notifier).sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } on AuthFailure catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return AuthLayout(
        icon: LucideIcons.mailCheck,
        title: 'Check your inbox',
        subtitle: ref.isDemo
            ? 'If an account exists for ${_email.text.trim()}, a reset link '
                  'will be sent there.'
            : 'If an account exists for ${_email.text.trim()}, we sent a '
                  '6-digit reset code there.',
        children: [
          const MockDataBanner(
            margin: EdgeInsets.only(bottom: 20),
            message:
                'Demo mode: no email was actually sent. Tap below to preview '
                'the reset-password screen the link would open.',
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => context.push(AppRoutes.resetPassword),
              child: Text(
                ref.isDemo ? 'Open reset link (demo)' : 'Enter the code',
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => setState(() => _sent = false),
              child: const Text('Use a different email'),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: () => context.go(AppRoutes.signIn),
              child: const Text('Back to sign in'),
            ),
          ),
        ],
      );
    }

    return AuthLayout(
      icon: LucideIcons.lock,
      title: 'Forgot password?',
      subtitle: ref.isDemo
          ? "Enter the email you signed up with and we'll send you a link to "
                'reset your password.'
          : "Enter the email you signed up with and we'll send you a "
                'code to reset your password.',
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: Validators.email,
            onFieldSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(LucideIcons.mail, size: 20),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          InlineError(_error!),
        ],
        const SizedBox(height: 20),
        LoadingButton(
          label: ref.isDemo ? 'Send reset link' : 'Send reset code',
          loading: _loading,
          onPressed: _submit,
        ),
        if (ref.isDemo) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.palette.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.lifeBuoy,
                  size: 18,
                  color: context.palette.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Tip: use error@example.com to preview the error state.',
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
