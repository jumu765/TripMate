import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_scroll_view.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/profile_form.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _user = ref.read(currentUserProvider);
  late final _name = TextEditingController(text: _user.name);
  late final _phone = TextEditingController(text: _user.phone);
  late final _bio = TextEditingController(text: _user.bio);
  late String _country = countries.contains(_user.country)
      ? _user.country
      : 'Other';
  late String? _avatarPath = _user.avatarPath;
  bool _saving = false;
  bool _dirty = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(backendProvider)
          .updateProfile(
            _user.copyWith(
              name: _name.text.trim(),
              phone: _phone.text.trim(),
              bio: _bio.text.trim(),
              country: _country,
              avatarPath: _avatarPath,
              clearAvatar: _avatarPath == null,
            ),
          );
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e.message);
      return;
    }
    if (!mounted) return;
    _dirty = false;
    showSuccess(context, 'Profile updated');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final preview = _user.copyWith(
      name: _name.text.isEmpty ? _user.name : _name.text,
      avatarPath: _avatarPath,
      clearAvatar: _avatarPath == null,
    );
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showConfirmDialog(
          context,
          title: 'Discard changes?',
          message: 'Your edits to your profile will be lost.',
          confirmLabel: 'Discard',
          destructive: true,
        );
        if (leave && context.mounted) {
          setState(() => _dirty = false);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: Form(
          key: _formKey,
          onChanged: _markDirty,
          child: FormScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              AvatarPicker(
                user: preview,
                onChanged: (p) => setState(() {
                  _avatarPath = p;
                  _dirty = true;
                }),
              ),
              const SizedBox(height: 24),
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
                initialValue: _user.email,
                enabled: false,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  helperText: 'Changing email will be available with sign-in',
                  prefixIcon: Icon(LucideIcons.mail, size: 20),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                validator: Validators.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number (optional)',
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
              const SizedBox(height: 14),
              TextFormField(
                controller: _bio,
                maxLines: 3,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Bio (optional)',
                  hintText: 'A line about how you like to travel',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              LoadingButton(
                label: 'Save changes',
                loading: _saving,
                onPressed: _save,
              ),
              if (ref.isDemo) ...[
                const SizedBox(height: 8),
                Text(
                  'Changes are saved in memory on this device only.',
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
