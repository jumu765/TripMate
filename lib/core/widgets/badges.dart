import 'package:material_ui/material_ui.dart';

import '../../data/models/booking.dart';
import '../../data/models/settlement.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'visuals.dart';

/// Small rounded label used for statuses, roles and tags.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    required this.background,
    this.icon,
    this.dense = false,
  });

  final String label;
  final Color color;
  final Color background;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 11 : 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: dense ? 10.5 : 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TripStatusBadge extends StatelessWidget {
  const TripStatusBadge(this.status, {super.key, this.onImage = false});

  final TripStatus status;

  /// Use a translucent style for placement on top of cover images.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    if (onImage) {
      return StatusPill(
        label: status.label,
        color: Colors.white,
        background: Colors.black.withValues(alpha: 0.35),
      );
    }
    return StatusPill(
      label: status.label,
      color: status.color(context),
      background: status.background(context),
    );
  }
}

class RoleBadge extends StatelessWidget {
  const RoleBadge(this.role, {super.key});
  final TripRole role;

  @override
  Widget build(BuildContext context) {
    final (color, bg) = switch (role) {
      TripRole.owner => (
        context.palette.warning,
        context.palette.warningContainer,
      ),
      TripRole.admin => (context.palette.info, context.palette.infoContainer),
      TripRole.member => (context.palette.muted, context.palette.surfaceAlt),
    };
    return StatusPill(
      label: role.label,
      icon: role.icon,
      color: color,
      background: bg,
      dense: true,
    );
  }
}

class MembershipBadge extends StatelessWidget {
  const MembershipBadge(this.status, {super.key});
  final MembershipStatus status;

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: status.label,
      color: status.color(context),
      background: status.background(context),
      dense: true,
    );
  }
}

class SettlementStatusBadge extends StatelessWidget {
  const SettlementStatusBadge(this.status, {super.key});
  final SettlementStatus status;

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: status.label,
      icon: status.icon,
      color: status.color(context),
      background: status.background(context),
      dense: true,
    );
  }
}

/// Public / Private / Custom indicator for a tour.
class TripVisibilityBadge extends StatelessWidget {
  const TripVisibilityBadge(
    this.visibility, {
    super.key,
    this.onImage = false,
    this.dense = true,
  });

  final TripVisibility visibility;
  final bool onImage;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (color, bg) = onImage
        ? (Colors.white, Colors.black.withValues(alpha: 0.35))
        : switch (visibility) {
            TripVisibility.public => (
              context.palette.positive,
              context.palette.positiveContainer,
            ),
            TripVisibility.private => (
              context.palette.muted,
              context.palette.surfaceAlt,
            ),
            TripVisibility.custom => (
              context.palette.info,
              context.palette.infoContainer,
            ),
          };
    return Semantics(
      label: '${visibility.label} tour',
      excludeSemantics: true,
      child: StatusPill(
        key: Key('visibility-${visibility.name}'),
        label: visibility.label,
        icon: visibility.icon,
        color: color,
        background: bg,
        dense: dense,
      ),
    );
  }
}

class BookingStatusBadge extends StatelessWidget {
  const BookingStatusBadge(this.status, {super.key});
  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, bg) = switch (status) {
      BookingStatus.pending => (
        context.palette.warning,
        context.palette.warningContainer,
      ),
      BookingStatus.confirmed => (
        context.palette.positive,
        context.palette.positiveContainer,
      ),
      BookingStatus.rejected => (
        context.palette.negative,
        context.palette.negativeContainer,
      ),
      BookingStatus.cancelled => (
        context.palette.muted,
        context.palette.surfaceAlt,
      ),
    };
    return StatusPill(
      key: Key('booking-status-${status.name}'),
      label: status.label,
      color: color,
      background: bg,
      dense: true,
    );
  }
}
