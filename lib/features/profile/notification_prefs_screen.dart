import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/preferences.dart';
import '../../data/backend/backend.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';

const _labels = <String, (String, String)>{
  'invitations': ('Trip invitations', 'When someone invites you to a trip'),
  'join_requests': (
    'Join requests',
    'When someone asks to join a trip you manage',
  ),
  'expenses': ('Expenses', 'New or edited expenses that include you'),
  'itinerary': ('Itinerary changes', 'Activities added or changed'),
  'settlements': ('Settlements', 'Payments to confirm and confirmations'),
  'reminders': (
    'Trip reminders',
    '3 days, 2 days and 1 day before a trip starts',
  ),
  'email_digest': ('Weekly email summary', 'A digest of trip activity'),
};

class NotificationPrefsScreen extends ConsumerWidget {
  const NotificationPrefsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPrefsProvider);
    final notifier = ref.read(notificationPrefsProvider.notifier);

    Widget toggle(String key) => SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(_labels[key]!.$1),
      subtitle: Text(_labels[key]!.$2),
      value: prefs[key] ?? false,
      onChanged: (v) {
        final before = prefs[key] ?? false;
        notifier.toggle(key, v);
        // Saved to the account so the server respects it when it creates
        // notifications. Undo the switch if saving fails.
        reportFailure(
          context,
          ref
              .read(backendProvider)
              .updateNotificationPrefs({key: v})
              .catchError((Object e) {
                notifier.toggle(key, before);
                throw e;
              }),
        );
      },
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const MockDataBanner(
            message:
                'These choices are saved on this device. Push and email '
                'delivery will start once the backend is connected.',
          ),
          const SectionHeader(title: 'In-app & push'),
          for (final k in [
            'invitations',
            'join_requests',
            'expenses',
            'itinerary',
            'settlements',
            'reminders',
          ])
            toggle(k),
          const SectionHeader(title: 'Email'),
          toggle('email_digest'),
        ],
      ),
    );
  }
}
