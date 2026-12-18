import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/backend/backend.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/trip.dart';
import '../../data/repositories/selectors.dart';

/// A trip's private group chat: group info, message history with live
/// updates, and the message box. Shown in the trip's "Group Chat" tab and
/// as the full-screen room opened from My Trips.
///
/// Only active members get here (the trip workspace is members-only), and
/// the database refuses everyone else anyway, for reading, sending and live
/// updates.
class TripChatView extends ConsumerStatefulWidget {
  const TripChatView({super.key, required this.trip, this.onOpenDetails});

  final Trip trip;

  /// Opens the trip details; defaults to the trip workspace's Overview.
  final VoidCallback? onOpenDetails;

  @override
  ConsumerState<TripChatView> createState() => _TripChatViewState();
}

class _TripChatViewState extends ConsumerState<TripChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _loading = true;
  bool _sending = false;
  String? _error;
  bool _newBelow = false;
  void Function()? _stopWatching;
  late final TripMateBackend _backend = ref.read(backendProvider);

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _scroll.addListener(_onScroll);
    _stopWatching = _backend.watchMessages(widget.trip.id);
    _load();
  }

  @override
  void dispose() {
    _stopWatching?.call();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _backend.loadMessages(widget.trip.id);
      if (!mounted) return;
      setState(() => _loading = false);
      unawaited(_backend.markChatRead(widget.trip.id));
    } on BackendFailure catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    }
  }

  /// The list is reversed: offset 0 is the latest message.
  bool get _atLatest => !_scroll.hasClients || _scroll.offset < 80;

  void _onScroll() {
    if (_newBelow && _atLatest) setState(() => _newBelow = false);
  }

  void _toLatest() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
    setState(() => _newBelow = false);
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _input.clear();
    try {
      await _backend.sendMessage(widget.trip.id, text);
      if (mounted) _toLatest();
    } on BackendFailure catch (e) {
      if (!mounted) return;
      // Give the text back so nothing typed is lost.
      if (_input.text.isEmpty) _input.text = text;
      showError(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final messages = ref.watch(tripMessagesProvider(trip.id));
    final me = ref.watch(currentUserIdProvider);

    // A live message arrived: keep it read while the chat is open, and
    // either follow it or offer a jump to it.
    ref.listen(tripMessagesProvider(trip.id), (before, after) {
      if (before == null || after.length <= before.length) return;
      unawaited(_backend.markChatRead(trip.id));
      final mine = after.last.senderId == me;
      if (_atLatest || mine) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _toLatest());
      } else {
        setState(() => _newBelow = true);
      }
    });

    final readOnly = trip.status == TripStatus.cancelled;
    return Column(
      children: [
        _GroupInfo(trip: trip, onOpenDetails: widget.onOpenDetails),
        const MockDataBanner(
          margin: EdgeInsets.fromLTRB(16, 8, 16, 0),
          message:
              'Demo chat: messages stay on this device and are not sent to '
              'anyone.',
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: _body(messages, me)),
              if (_newBelow)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: FilledButton.tonalIcon(
                      key: const Key('chat-new-below'),
                      onPressed: _toLatest,
                      icon: const Icon(LucideIcons.arrowDown, size: 16),
                      label: const Text('New messages'),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (readOnly)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'This trip was cancelled. Its chat is read-only.',
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          )
        else
          _Composer(controller: _input, sending: _sending, onSend: _send),
      ],
    );
  }

  Widget _body(List<ChatMessage> messages, String me) {
    if (_loading && messages.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(key: Key('chat-loading')),
      );
    }
    if (_error != null && messages.isEmpty) {
      return ErrorState(
        title: 'Could not load the chat',
        message: _error!,
        onRetry: _load,
      );
    }
    if (messages.isEmpty) {
      return const EmptyState(
        key: Key('chat-empty'),
        icon: LucideIcons.messagesSquare,
        title: 'No messages yet',
        message: 'Say hello to your group and start planning together.',
        compact: true,
      );
    }
    return ListView.builder(
      key: const Key('chat-list'),
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: messages.length,
      itemBuilder: (context, i) {
        final index = messages.length - 1 - i;
        final m = messages[index];
        final previous = index > 0 ? messages[index - 1] : null;
        final newDay =
            previous == null || !_sameDay(previous.createdAt, m.createdAt);
        final grouped =
            !newDay &&
            previous.senderId == m.senderId &&
            m.createdAt.difference(previous.createdAt).inMinutes < 5;
        return Column(
          children: [
            if (newDay) _DayLabel(m.createdAt),
            _Bubble(message: m, mine: m.senderId == me, grouped: grouped),
          ],
        );
      },
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Trip name, destination, dates, member count and members, plus a
/// shortcut to the trip details.
class _GroupInfo extends ConsumerWidget {
  const _GroupInfo({required this.trip, this.onOpenDetails});
  final Trip trip;
  final VoidCallback? onOpenDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(activeMembersProvider(trip.id));
    return Material(
      color: context.palette.surfaceAlt,
      child: Padding(
        key: const Key('chat-group-info'),
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trip.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${trip.destination} · '
                    '${Dates.range(trip.startDate, trip.endDate)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: '${members.length} members. Show the member list.',
              child: InkWell(
                key: const Key('chat-members'),
                borderRadius: BorderRadius.circular(20),
                onTap: () => _showMembers(context, ref),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AvatarStack(
                        userIds: [for (final m in members) m.userId],
                        size: 26,
                        max: 3,
                      ),
                      const SizedBox(width: 6),
                      Text('${members.length}', style: context.text.labelLarge),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              key: const Key('chat-trip-details'),
              tooltip: 'Trip details',
              icon: const Icon(LucideIcons.info, size: 20),
              onPressed:
                  onOpenDetails ?? () => context.push(AppRoutes.trip(trip.id)),
            ),
          ],
        ),
      ),
    );
  }

  void _showMembers(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final members = ref.watch(activeMembersProvider(trip.id));
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Group members (${members.length})',
                    style: context.text.titleMedium,
                  ),
                ),
                for (final m in members)
                  ListTile(
                    leading: UserAvatarById(userId: m.userId, size: 36),
                    title: Text(
                      ref.watch(userByIdProvider(m.userId))?.name ?? 'Member',
                    ),
                    subtitle: Text(m.role.label),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DayLabel extends StatelessWidget {
  const _DayLabel(this.day);
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(day.year, day.month, day.day);
    final label = d == today
        ? 'Today'
        : d == today.subtract(const Duration(days: 1))
        ? 'Yesterday'
        : Dates.weekday(day);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        label,
        style: context.text.labelSmall?.copyWith(color: context.palette.muted),
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.grouped,
  });

  final ChatMessage message;
  final bool mine;

  /// Same sender as the message above, within a few minutes: no name or
  /// photo again.
  final bool grouped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sender = message.senderId == null
        ? null
        : ref.watch(userByIdProvider(message.senderId!));
    final name = sender?.name ?? 'Former member';
    final colors = context.colors;
    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.72,
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: mine ? colors.primary : context.palette.surfaceAlt,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(mine ? 16 : 4),
          bottomRight: Radius.circular(mine ? 4 : 16),
        ),
      ),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!mine && !grouped)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                name,
                style: context.text.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          SelectableText(
            message.body,
            style: context.text.bodyMedium?.copyWith(
              color: mine ? colors.onPrimary : null,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            Dates.time(message.createdAt),
            style: context.text.labelSmall?.copyWith(
              color: mine
                  ? colors.onPrimary.withValues(alpha: 0.8)
                  : context.palette.muted,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      label: '${mine ? 'You' : name}, ${Dates.time(message.createdAt)}',
      child: Padding(
        padding: EdgeInsets.only(top: grouped ? 2 : 8),
        child: Row(
          mainAxisAlignment: mine
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!mine)
              SizedBox(
                width: 36,
                child: grouped ? null : UserAvatar(user: sender, size: 30),
              ),
            bubble,
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final canSend = controller.text.trim().isNotEmpty && !sending;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(top: BorderSide(color: context.colors.outlineVariant)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('chat-input'),
                controller: controller,
                minLines: 1,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  hintText: 'Message your group',
                  counterText: '',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              key: const Key('chat-send'),
              tooltip: 'Send',
              onPressed: canSend ? onSend : null,
              icon: sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.sendHorizontal, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

/// The group room as a page of its own (opened from My Trips).
class TripChatScreen extends ConsumerWidget {
  const TripChatScreen({super.key, required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(tripId));
    final role = ref.watch(myRoleProvider(tripId));
    if (trip == null || role == null) {
      // Not an active member: no room (the database agrees).
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: LucideIcons.lock,
          title: 'Members only',
          message:
              'Only the organiser and approved members can open this group '
              'chat.',
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Group chat')),
      body: TripChatView(trip: trip),
    );
  }
}
