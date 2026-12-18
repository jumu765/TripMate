import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

enum LegalDoc { privacy, terms }

const _privacy = [
  (
    'Draft notice',
    'This is placeholder text for the UI preview and is not a final legal '
        'document. It must be reviewed before TripMate is released.',
  ),
  (
    'What we collect',
    'Your name, email address, optional phone number, country and profile '
        'photo; the trips you create or join; itinerary items, expenses, '
        'receipts and recorded payments you add.',
  ),
  (
    'Who can see it',
    'Trip details, itinerary, expenses and balances are visible only to '
        'active members of that trip. Public trips show a limited preview in '
        'Explore.',
  ),
  (
    'Payments',
    'TripMate does not process or transfer money. Recorded payments are '
        'notes made by members.',
  ),
  (
    'Your choices',
    'You can edit your profile, leave trips and change notification '
        'preferences at any time. You can delete your account in Settings → '
        'Delete account. Your profile, photo, bookings and notifications are '
        'deleted. In trips with other people, your expenses, settlements and '
        'messages stay for their records and show as "Deleted user".',
  ),
];

const _terms = [
  (
    'Draft notice',
    'This is placeholder text for the UI preview and is not a final legal '
        'document. It must be reviewed before TripMate is released.',
  ),
  (
    'Using TripMate',
    'Use TripMate to plan trips with people you know. Do not post unlawful, '
        'misleading or harmful content.',
  ),
  (
    'Trip owners',
    'Trip owners and admins manage membership and trip details, and are '
        'responsible for who they invite.',
  ),
  (
    'Money between members',
    'Expense splits and balances are calculations to help you settle up. '
        'Members are responsible for paying each other.',
  ),
  (
    'Changes',
    'These terms may change as the service develops. We will tell you about '
        'material changes in the app.',
  ),
];

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc doc;

  @override
  Widget build(BuildContext context) {
    final sections = doc == LegalDoc.privacy ? _privacy : _terms;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          doc == LegalDoc.privacy ? 'Privacy policy' : 'Terms of service',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'Last updated: draft',
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
          for (final (title, body) in sections) ...[
            const SizedBox(height: 20),
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: 6),
            Text(body, style: context.text.bodyMedium),
          ],
        ],
      ),
    );
  }
}
