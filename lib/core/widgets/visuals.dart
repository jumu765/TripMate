import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/app_notification.dart';
import '../../data/models/expense.dart';
import '../../data/models/itinerary_item.dart';
import '../../data/models/settlement.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../theme/app_colors.dart';

/// Icon + colour pair used for categories and statuses.
class Visual {
  const Visual(this.icon, this.color);
  final IconData icon;
  final Color color;
}

extension TripCategoryVisual on TripCategory {
  IconData get icon => switch (this) {
    TripCategory.beach => LucideIcons.palmtree,
    TripCategory.mountain => LucideIcons.mountainSnow,
    TripCategory.forest => LucideIcons.trees,
    TripCategory.city => LucideIcons.building2,
    TripCategory.cultural => LucideIcons.landmark,
    TripCategory.adventure => LucideIcons.sailboat,
  };
}

extension TripVisibilityVisual on TripVisibility {
  IconData get icon => switch (this) {
    TripVisibility.public => LucideIcons.globe,
    TripVisibility.private => LucideIcons.lock,
    TripVisibility.custom => LucideIcons.usersRound,
  };
}

extension ExpenseCategoryVisual on ExpenseCategory {
  Visual get visual => switch (this) {
    ExpenseCategory.food => const Visual(
      LucideIcons.utensils,
      Color(0xFFF97352),
    ),
    ExpenseCategory.transport => const Visual(
      LucideIcons.bus,
      Color(0xFF0EA5E9),
    ),
    ExpenseCategory.accommodation => const Visual(
      LucideIcons.bed,
      Color(0xFF6366F1),
    ),
    ExpenseCategory.activities => const Visual(
      LucideIcons.sailboat,
      Color(0xFF0F766E),
    ),
    ExpenseCategory.tickets => const Visual(
      LucideIcons.ticket,
      Color(0xFFF59E0B),
    ),
    ExpenseCategory.shopping => const Visual(
      LucideIcons.shoppingBag,
      Color(0xFFDB2777),
    ),
    ExpenseCategory.other => const Visual(
      LucideIcons.receipt,
      Color(0xFF64748B),
    ),
  };
}

extension ActivityTypeVisual on ActivityType {
  Visual get visual => switch (this) {
    ActivityType.transport => const Visual(LucideIcons.bus, Color(0xFF0EA5E9)),
    ActivityType.stay => const Visual(LucideIcons.hotel, Color(0xFF6366F1)),
    ActivityType.food => const Visual(
      LucideIcons.utensilsCrossed,
      Color(0xFFF97352),
    ),
    ActivityType.sightseeing => const Visual(
      LucideIcons.camera,
      Color(0xFF0F766E),
    ),
    ActivityType.activity => const Visual(
      LucideIcons.footprints,
      Color(0xFFF59E0B),
    ),
    ActivityType.other => const Visual(LucideIcons.mapPin, Color(0xFF64748B)),
  };
}

extension NotificationTypeVisual on NotificationType {
  Visual get visual => switch (this) {
    NotificationType.invitation => const Visual(
      LucideIcons.mailCheck,
      Color(0xFF6366F1),
    ),
    NotificationType.joinRequest => const Visual(
      LucideIcons.userPlus,
      Color(0xFF0EA5E9),
    ),
    NotificationType.member => const Visual(
      LucideIcons.users,
      Color(0xFF8B5CF6),
    ),
    NotificationType.expense => const Visual(
      LucideIcons.receiptText,
      Color(0xFFF97352),
    ),
    NotificationType.itinerary => const Visual(
      LucideIcons.calendarDays,
      Color(0xFF0F766E),
    ),
    NotificationType.settlement => const Visual(
      LucideIcons.handCoins,
      Color(0xFF16A34A),
    ),
    NotificationType.message => const Visual(
      LucideIcons.messageCircle,
      Color(0xFF2563EB),
    ),
    NotificationType.reminder => const Visual(
      LucideIcons.alarmClock,
      Color(0xFFE11D48),
    ),
    NotificationType.system => const Visual(
      LucideIcons.sparkles,
      Color(0xFFF59E0B),
    ),
  };
}

extension TripStatusVisual on TripStatus {
  Color color(BuildContext context) => switch (this) {
    TripStatus.upcoming => context.palette.info,
    TripStatus.ongoing => context.palette.positive,
    TripStatus.completed => context.palette.muted,
    TripStatus.cancelled => context.palette.negative,
  };

  Color background(BuildContext context) => switch (this) {
    TripStatus.upcoming => context.palette.infoContainer,
    TripStatus.ongoing => context.palette.positiveContainer,
    TripStatus.completed => context.palette.surfaceAlt,
    TripStatus.cancelled => context.palette.negativeContainer,
  };
}

extension TripRoleVisual on TripRole {
  IconData get icon => switch (this) {
    TripRole.owner => LucideIcons.crown,
    TripRole.admin => LucideIcons.shieldCheck,
    TripRole.member => LucideIcons.user,
  };
}

extension MembershipStatusVisual on MembershipStatus {
  Color color(BuildContext context) => switch (this) {
    MembershipStatus.active => context.palette.positive,
    MembershipStatus.invited => context.palette.info,
    MembershipStatus.requested => context.palette.warning,
    MembershipStatus.declined => context.palette.negative,
  };

  Color background(BuildContext context) => switch (this) {
    MembershipStatus.active => context.palette.positiveContainer,
    MembershipStatus.invited => context.palette.infoContainer,
    MembershipStatus.requested => context.palette.warningContainer,
    MembershipStatus.declined => context.palette.negativeContainer,
  };
}

extension SettlementStatusVisual on SettlementStatus {
  Color color(BuildContext context) => switch (this) {
    SettlementStatus.pending => context.palette.warning,
    SettlementStatus.confirmed => context.palette.positive,
    SettlementStatus.rejected => context.palette.negative,
  };

  Color background(BuildContext context) => switch (this) {
    SettlementStatus.pending => context.palette.warningContainer,
    SettlementStatus.confirmed => context.palette.positiveContainer,
    SettlementStatus.rejected => context.palette.negativeContainer,
  };

  IconData get icon => switch (this) {
    SettlementStatus.pending => LucideIcons.clock,
    SettlementStatus.confirmed => LucideIcons.circleCheck,
    SettlementStatus.rejected => LucideIcons.circleX,
  };
}
