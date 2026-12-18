import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import '../profile/widgets/profile_form.dart';
import 'auth_return.dart';
import 'widgets/auth_layout.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _user = ref.read(currentUserProvider);
  late final _name = TextEditingController(text: _user.name);
  late final _phone = TextEditingController(text: _user.phone);
  late String _country = countries.contains(_user.country)
      ? _user.country
      : 'Bangladesh';
  late String? _avatarPath = _user.avatarPath;
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate() || _loading) return;
    setState(() => _loading = true);
    final backend = ref.read(backendProvider);
    // Start from the latest saved profile (it may have loaded after this
    // screen opened) so no other field is overwritten.
    final saved = ref.read(currentUserProvider);
    try {
      await backend.updateProfile(
        saved.copyWith(
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          country: _country,
          avatarPath: _avatarPath,
          clearAvatar: _avatarPath == null,
        ),
      );
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showError(context, e.message);
      return;
    }
    if (!mounted) return;
    showSuccess(context, savedMessage(backend, 'Profile saved'));
    goAfterSignIn(context, ref.read(authReturnProvider));
  }

  @override
  Widget build(BuildContext context) {
    final preview = _user.copyWith(
      name: _name.text.isEmpty ? _user.name : _name.text,
      avatarPath: _avatarPath,
      clearAvatar: _avatarPath == null,
    );
    return AuthLayout(
      title: 'Set up your profile',
      subtitle: 'Help your travel buddies recognise you.',
      showBack: false,
      children: [
        AvatarPicker(
          user: preview,
          onChanged: (p) => setState(() => _avatarPath = p),
        ),
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                validator: Validators.name,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(LucideIcons.user, size: 20),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                validator: Validators.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number (optional)',
                  hintText: '+880 1XXX-XXXXXX',
                  prefixIcon: Icon(LucideIcons.phone, size: 20),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _country,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Country',
                  prefixIcon: Icon(LucideIcons.globe, size: 20),
                ),
                items: [
                  for (final c in countries)
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) => setState(() => _country = v ?? _country),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        LoadingButton(
          label: 'Save profile',
          loading: _loading,
          onPressed: _save,
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: () =>
                goAfterSignIn(context, ref.read(authReturnProvider)),
            child: const Text('Skip for now'),
          ),
        ),
      ],
    );
  }
}
