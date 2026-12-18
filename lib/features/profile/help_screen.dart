import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';

const _faq = [
  (
    'How do I create a trip?',
    'Open the Trips tab and tap "New trip". Add a title, destination, dates '
        'and visibility. You become the trip owner.',
  ),
  (
    'How do I invite friends?',
    'Open a trip, go to Members and tap "Invite". Owners and admins can invite '
        'by email. The invitee accepts from their Invitations screen.',
  ),
  (
    'How are expenses split?',
    'Choose equal, custom amounts or percentages, and select which members '
        'share it. Equal splits give any leftover paisa to the first members '
        'so the shares always add up exactly.',
  ),
  (
    'What does the balance mean?',
    'Your balance is what you paid minus your share of expenses, adjusted by '
        'confirmed payments. Positive means others owe you; negative means you '
        'owe others.',
  ),
  (
    'Does TripMate send money?',
    'No. TripMate only records repayments. Pay each other with cash, bKash, '
        'Nagad or a bank transfer, then record the payment in the app.',
  ),
  (
    'Why is a payment "pending"?',
    'A payment counts towards balances only after the person who received it '
        'confirms it.',
  ),
  (
    'Who can edit a trip?',
    'Owners and admins can edit trip details, members and the itinerary. '
        'Any active member can add expenses. Only the owner can delete a trip.',
  ),
];

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & FAQ')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionHeader(title: 'Frequently asked questions'),
          for (final (q, a) in _faq)
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 20),
              childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              expandedAlignment: Alignment.centerLeft,
              title: Text(q, style: context.text.titleSmall),
              children: [Text(a, style: context.text.bodyMedium)],
            ),
          const SectionHeader(title: 'Still need help?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(LucideIcons.mail, size: 20),
                    title: const Text('Contact support'),
                    subtitle: const Text('support@tripmate.example'),
                    onTap: () => showComingSoon(context, 'Contact support'),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(LucideIcons.bug, size: 20),
                    title: const Text('Report a problem'),
                    onTap: () => showComingSoon(context, 'Problem reports'),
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
