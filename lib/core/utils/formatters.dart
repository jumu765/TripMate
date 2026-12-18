import 'package:intl/intl.dart';

/// All money in TripMate is stored as integer minor units (paisa / cents)
/// to avoid floating-point rounding errors. 1 BDT = 100 paisa.
/// This mirrors the planned PostgreSQL `NUMERIC(12,2)` columns.
abstract final class Money {
  static const String symbol = '৳';
  static const String currencyCode = 'BDT';

  static final NumberFormat _whole = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _decimal = NumberFormat('#,##0.00', 'en_US');
  static final NumberFormat _compact = NumberFormat.compact(locale: 'en_US');

  /// Formats [cents] as `৳12,500` or `৳250.25` when there are paisa.
  static String format(int cents, {bool signed = false}) {
    final negative = cents < 0;
    final abs = cents.abs();
    final body = abs % 100 == 0
        ? _whole.format(abs ~/ 100)
        : _decimal.format(abs / 100);
    final sign = negative ? '-' : (signed && cents > 0 ? '+' : '');
    return '$sign$symbol$body';
  }

  /// Short form for charts and tight spaces, e.g. `৳12.5K`.
  static String compact(int cents) => '$symbol${_compact.format(cents / 100)}';

  static final RegExp _amount = RegExp(r'^(-?)(\d*)(?:\.(\d{0,2}))?$');

  /// Parses user input such as `1,250.50` into cents. Returns null if invalid.
  ///
  /// Accepts plain decimal numbers with at most two decimal places (the
  /// database stores `NUMERIC(12,2)`). Exponents (`1e3`), extra decimals
  /// (`12.345`) and other text are rejected instead of silently rounded.
  /// The conversion is exact: no floating-point maths is involved.
  static int? parse(String input) {
    final cleaned = input.replaceAll(',', '').replaceAll(symbol, '').trim();
    final m = _amount.firstMatch(cleaned);
    if (m == null) return null;
    final whole = m.group(2)!;
    final fraction = m.group(3) ?? '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    if (whole.length > 15) return null;
    final cents =
        int.parse(whole.isEmpty ? '0' : whole) * 100 +
        int.parse(fraction.padRight(2, '0'));
    return m.group(1) == '-' ? -cents : cents;
  }

  /// Converts cents to an editable string without symbol, e.g. `1250.5`.
  static String toInput(int cents) {
    if (cents % 100 == 0) return (cents ~/ 100).toString();
    return (cents / 100).toStringAsFixed(2);
  }
}

/// Hides most of an email's local part, e.g. `traveller@example.com` →
/// `tr******r@example.com`, so a screen can show where a code was sent without
/// displaying the full address. The domain stays visible.
String maskEmail(String email) {
  final at = email.lastIndexOf('@');
  if (at <= 0) return email;
  final local = email.substring(0, at);
  final domain = email.substring(at);
  if (local.length <= 2) return '${local[0]}*$domain';
  final hidden = (local.length - 3).clamp(3, 8);
  return '${local.substring(0, 2)}${'*' * hidden}'
      '${local.substring(local.length - 1)}$domain';
}

abstract final class Dates {
  static final DateFormat _day = DateFormat('d MMM yyyy');
  static final DateFormat _dayShort = DateFormat('d MMM');
  static final DateFormat _weekday = DateFormat('EEE, d MMM');
  static final DateFormat _weekdayLong = DateFormat('EEEE, d MMMM');
  static final DateFormat _time = DateFormat('h:mm a');
  static final DateFormat _month = DateFormat('MMM yyyy');

  static DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String day(DateTime d) => _day.format(d);
  static String dayShort(DateTime d) => _dayShort.format(d);
  static String weekday(DateTime d) => _weekday.format(d);
  static String weekdayLong(DateTime d) => _weekdayLong.format(d);
  static String time(DateTime d) => _time.format(d);
  static String month(DateTime d) => _month.format(d);

  /// `12 – 16 Dec 2026`, `28 Dec – 2 Jan 2027`, or a single day.
  static String range(DateTime start, DateTime end) {
    if (dateOnly(start) == dateOnly(end)) return day(start);
    if (start.year == end.year && start.month == end.month) {
      return '${start.day} – ${_day.format(end)}';
    }
    if (start.year == end.year) {
      return '${_dayShort.format(start)} – ${_day.format(end)}';
    }
    return '${_day.format(start)} – ${_day.format(end)}';
  }

  /// `Just now`, `5m ago`, `3h ago`, `Yesterday`, `4d ago`, or a date.
  static String relative(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.isNegative) return day(d);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return day(d);
  }

  /// `In 18 days`, `Tomorrow`, `Today`, `3 days ago`.
  static String countdown(DateTime d) {
    final days = dateOnly(d).difference(today()).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    if (days == -1) return 'Yesterday';
    if (days > 1) return 'In $days days';
    return '${-days} days ago';
  }
}

/// Initials for avatars: "Nadia Islam" → "NI".
String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// First name only: "Nadia Islam" → "Nadia".
String firstNameOf(String name) => name.trim().split(RegExp(r'\s+')).first;
