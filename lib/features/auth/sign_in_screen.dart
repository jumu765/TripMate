import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import 'auth_controller.dart';
import 'auth_return.dart';
import 'guest_gate.dart';
import 'widgets/auth_layout.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(
    text: ref.read(authProvider.notifier).rememberedEmail ?? '',
  );
  final _password = TextEditingController();
  bool _remember = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate() || _loading) return;
    setState(() => _loading = true);
    try {
      await ref
          .read(authProvider.notifier)
          .signIn(
            email: _email.text,
            password: _password.text,
            rememberMe: _remember,
          );
      if (!mounted) return;
      if (ref.read(authProvider).loginEmail != null) {
        // Password accepted: now the code emailed to the registered address.
        context.push(AppRoutes.verifyLogin);
        return;
      }
      // Back to what the guest was doing (e.g. the tour's booking form).
      goAfterSignIn(context, ref.read(authReturnProvider));
    } on AuthFailure catch (e) {
      if (e.needsVerification && mounted) {
        showInfo(context, e.message);
        context.push(AppRoutes.verifyEmail);
        return;
      }
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Welcome back',
      subtitle: 'Sign in to continue planning your trips.',
      showBack: false,
      children: [
        const SignInReasonBanner(),
        const MockDataBanner(
          margin: EdgeInsets.only(bottom: 20),
          message:
              'Demo sign-in: any valid email and password (8+ characters, '
              'letters and numbers) signs you in as the sample user. No '
              'email is sent, so the email code step is skipped; real '
              'accounts must enter the code emailed to them. Use '
              'error@example.com to preview the error state.',
        ),
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              children: [
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.email,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(LucideIcons.mail, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                PasswordField(
                  controller: _password,
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Password is required' : null,
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Checkbox(
              value: _remember,
              onChanged: (v) => setState(() => _remember = v ?? false),
            ),
            // Flexible children keep this row inside narrow phones and large
            // system font sizes instead of overflowing.
            Flexible(
              child: GestureDetector(
                onTap: () => setState(() => _remember = !_remember),
                child: const Text(
                  'Remember me',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const Spacer(),
            Flexible(
              flex: 2,
              child: TextButton(
                onPressed: () => context.push(AppRoutes.forgotPassword),
                child: const Text(
                  'Forgot password?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          InlineError(_error!),
        ],
        const SizedBox(height: 16),
        LoadingButton(label: 'Sign in', loading: _loading, onPressed: _submit),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'or',
                style: context.text.labelMedium?.copyWith(
                  color: context.palette.muted,
                ),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => showComingSoon(context, 'Google sign-in'),
            icon: const Icon(LucideIcons.globe, size: 18),
            label: const Text('Continue with Google'),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                "Don't have an account?",
                style: context.text.bodyMedium?.copyWith(
                  color: context.palette.muted,
                ),
              ),
              TextButton(
                onPressed: () => context.push(AppRoutes.signUp),
                child: const Text('Sign up'),
              ),
            ],
          ),
        ),
        const ContinueAsGuestButton(),
      ],
    );
  }
}
