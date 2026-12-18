import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/trip_member.dart';
import '../../core/config/app_config.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/selectors.dart';

/// Invite existing TripMate users (search) or send an email invite (UI).
class InviteMemberScreen extends ConsumerStatefulWidget {
  const InviteMemberScreen({super.key, required this.tripId});
  final String tripId;

  @override
  ConsumerState<InviteMemberScreen> createState() => _InviteMemberScreenState();
}

class _InviteMemberScreenState extends ConsumerState<InviteMemberScreen> {
  final _search = TextEditingController();
  final _message = TextEditingController();
  final Set<String> _selected = {};
  TripRole _role = TripRole.member;
  bool _sending = false;

  @override
  void dispose() {
    _search.dispose();
    _message.dispose();
    super.dispose();
  }

  /// Sends one invitation per address. Invitations are keyed by email on
  /// the server, so people without an account yet can be invited too.
  Future<void> _invite(List<String> emails) async {
    if (emails.isEmpty || _sending) return;
    setState(() => _sending = true);
    final backend = ref.read(backendProvider);
    var sent = 0;
    String? error;
    for (final email in emails) {
      try {
        await backend.inviteMember(
          tripId: widget.tripId,
          email: email,
          role: _role,
          message: _message.text.trim(),
        );
        sent++;
      } on BackendFailure catch (e) {
        error ??= emails.length == 1 ? e.message : '$email: ${e.message}';
      }
    }
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) {
      if (sent > 0) _selected.clear();
      showError(context, error);
      return;
    }
    showSuccess(
      context,
      '$sent invitation${sent == 1 ? '' : 's'} sent'
      '${backend.mode == DataMode.mock ? ' (demo: no email or push sent)' : ''}',
    );
    context.pop();
  }

  Future<void> _send() {
    final users = {for (final u in ref.read(usersProvider)) u.id: u};
    return _invite([
      for (final id in _selected)
        if (users[id] != null && users[id]!.email.isNotEmpty) users[id]!.email,
    ]);
  }

  Future<void> _inviteByEmail() async {
    final email = _search.text.trim();
    if (Validators.email(email) != null) {
      showError(context, 'Enter a full email address to invite by email');
      return;
    }
    await _invite([email]);
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripByIdProvider(widget.tripId));
    final role = ref.watch(myRoleProvider(widget.tripId));
    if (trip == null) return const NotFoundScreen(title: 'Trip not found');
    if (role == null || !role.canManageMembers) {
      return Scaffold(
        appBar: AppBar(title: const Text('Invite members')),
        body: const EmptyState(
          icon: LucideIcons.lock,
          title: 'Not allowed',
          message: 'Only the trip owner and admins can invite members.',
        ),
      );
    }

    final me = ref.watch(currentUserIdProvider);
    final memberships = {
      for (final m in ref.watch(tripMembershipsProvider(widget.tripId)))
        m.userId: m,
    };
    final q = _search.text.trim().toLowerCase();
    final people = ref
        .watch(usersProvider)
        .where((u) => u.id != me && u.email.isNotEmpty)
        .where(
          (u) =>
              q.isEmpty ||
              u.name.toLowerCase().contains(q) ||
              u.email.toLowerCase().contains(q),
        )
        .toList();
    final active = ref.watch(activeMembersProvider(widget.tripId)).length;
    final spots = trip.maxMembers - active;

    return Scaffold(
      appBar: AppBar(title: const Text('Invite members')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                hintText: 'Search by name or email',
                prefixIcon: const Icon(LucideIcons.search, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Icon(LucideIcons.users, size: 14, color: context.palette.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    spots > 0
                        ? '$spots spot${spots == 1 ? '' : 's'} left in this trip'
                        : 'This trip is full. Increase the group size in trip settings.',
                    style: context.text.labelMedium?.copyWith(
                      color: spots > 0
                          ? context.palette.muted
                          : context.palette.negative,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (people.isNotEmpty &&
              Validators.email(_search.text.trim()) == null &&
              !people.any((u) => u.email.toLowerCase() == q))
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(LucideIcons.mail),
              title: Text('Invite ${_search.text.trim()} by email'),
              onTap: _sending ? null : _inviteByEmail,
            ),
          Expanded(
            child: people.isEmpty
                ? EmptyState(
                    icon: LucideIcons.mail,
                    title: 'No TripMate users found',
                    message:
                        'Invite "${_search.text.trim()}" by email instead. '
                        'They can join after creating an account.',
                    actionLabel: _sending ? 'Sending…' : 'Invite by email',
                    onAction: _sending ? null : _inviteByEmail,
                    compact: true,
                  )
                : ListView.builder(
                    itemCount: people.length,
                    itemBuilder: (context, i) {
                      final u = people[i];
                      final m = memberships[u.id];
                      final blocked =
                          m != null && m.status != MembershipStatus.declined;
                      final selected = _selected.contains(u.id);
                      return CheckboxListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ),
                        value: blocked ? true : selected,
                        onChanged: blocked
                            ? null
                            : (v) => setState(() {
                                if (v == true) {
                                  if (_selected.length >= spots) {
                                    showError(
                                      context,
                                      'Not enough spots left in this trip',
                                    );
                                    return;
                                  }
                                  _selected.add(u.id);
                                } else {
                                  _selected.remove(u.id);
                                }
                              }),
                        secondary: UserAvatar(user: u, size: 42),
                        title: Text(u.name, style: context.text.titleSmall),
                        subtitle: blocked
                            ? Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: m.isActive
                                      ? const StatusPill(
                                          label: 'Already a member',
                                          color: Colors.grey,
                                          background: Color(0x14000000),
                                          dense: true,
                                        )
                                      : MembershipBadge(m.status),
                                ),
                              )
                            : Text(u.email, style: context.text.bodySmall),
                      );
                    },
                  ),
          ),
          if (_selected.isNotEmpty)
            SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  border: Border(
                    top: BorderSide(color: context.colors.outlineVariant),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text('Invite as', style: context.text.labelLarge),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SegmentedButton<TripRole>(
                            segments: const [
                              ButtonSegment(
                                value: TripRole.member,
                                label: Text('Member'),
                              ),
                              ButtonSegment(
                                value: TripRole.admin,
                                label: Text('Admin'),
                              ),
                            ],
                            selected: {_role},
                            showSelectedIcon: false,
                            onSelectionChanged: role == TripRole.owner
                                ? (s) => setState(() => _role = s.first)
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _message,
                      maxLength: 160,
                      decoration: const InputDecoration(
                        hintText: 'Add a short message (optional)',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    LoadingButton(
                      label:
                          'Send ${_selected.length} invitation${_selected.length == 1 ? '' : 's'}',
                      icon: LucideIcons.send,
                      loading: _sending,
                      onPressed: _send,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
