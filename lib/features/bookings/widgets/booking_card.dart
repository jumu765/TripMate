import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/badges.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/booking.dart';

/// One booking. [showContact] is true only on the organiser's screen, where
/// the database has already limited the list to that tour's bookings.
class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.booking,
    required this.title,
    this.subtitle,
    this.showContact = false,
    this.actions = const [],
    this.onTap,
  });

  final TourBooking booking;
  final String title;
  final String? subtitle;
  final bool showContact;
  final List<Widget> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final muted = context.text.bodySmall?.copyWith(
      color: context.palette.muted,
    );
    return AppCard(
      key: Key('booking-${b.id}'),
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleSmall),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: muted),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              BookingStatusBadge(b.status),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _Fact(LucideIcons.calendarDays, Dates.day(b.preferredDate)),
              _Fact(
                LucideIcons.users,
                b.participants == 1 ? '1 person' : '${b.participants} people',
              ),
              _Fact(LucideIcons.clock, 'Sent ${Dates.day(b.createdAt)}'),
            ],
          ),
          if (showContact) ...[
            const Divider(height: 22),
            _ContactRow(
              key: Key('booking-phone-${b.id}'),
              icon: LucideIcons.phone,
              value: b.phone,
              uri: Uri(scheme: 'tel', path: b.phone),
              actionLabel: 'Call',
            ),
            _ContactRow(
              key: Key('booking-email-${b.id}'),
              icon: LucideIcons.mail,
              value: b.email,
              uri: Uri(scheme: 'mailto', path: b.email),
              actionLabel: 'Email',
            ),
          ],
          if (b.message.isNotEmpty) ...[
            const SizedBox(height: 10),
            _Quote(label: showContact ? 'Message' : 'Your message', b.message),
          ],
          if (b.responseNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            _Quote(label: 'Organiser’s note', b.responseNote),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: context.palette.muted),
        const SizedBox(width: 5),
        Text(text, style: context.text.bodySmall),
      ],
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote(this.text, {required this.label});
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 2),
          Text(text, style: context.text.bodyMedium),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    super.key,
    required this.icon,
    required this.value,
    required this.uri,
    required this.actionLabel,
  });

  final IconData icon;
  final String value;
  final Uri uri;
  final String actionLabel;

  Future<void> _open(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      await Clipboard.setData(ClipboardData(text: value));
      if (context.mounted) {
        showInfo(context, 'Copied $value');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: context.colors.primary),
        const SizedBox(width: 8),
        Expanded(child: SelectableText(value, style: context.text.bodyMedium)),
        IconButton(
          tooltip: 'Copy',
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: value));
            if (context.mounted) showInfo(context, 'Copied');
          },
          icon: const Icon(LucideIcons.copy, size: 16),
        ),
        TextButton(onPressed: () => _open(context), child: Text(actionLabel)),
      ],
    );
  }
}
