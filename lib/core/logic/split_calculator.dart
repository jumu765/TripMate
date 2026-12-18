/// Pure functions for splitting an expense between participants.
///
/// All amounts are integer paisa. Every function guarantees that the
/// returned shares add up exactly to the total (no lost or extra paisa).
///
/// Rounding rule: the total is divided as evenly as possible. Any leftover
/// paisa (at most one per participant) go to the participants listed first.
/// Example: ৳1,000.00 between 3 people → ৳333.34, ৳333.33, ৳333.33.
abstract final class SplitCalculator {
  /// Splits [totalCents] evenly between [participantIds].
  static Map<String, int> equal(int totalCents, List<String> participantIds) {
    if (participantIds.isEmpty) return const {};
    final count = participantIds.length;
    final base = totalCents ~/ count;
    final remainder = totalCents - base * count;
    return {
      for (var i = 0; i < count; i++)
        participantIds[i]: base + (i < remainder ? 1 : 0),
    };
  }

  /// Splits [totalCents] by percentages (which should add up to 100).
  ///
  /// Uses the largest-remainder method so that the shares always sum to
  /// the total even when percentages produce fractions of a paisa.
  static Map<String, int> percentage(
    int totalCents,
    Map<String, double> percents,
  ) {
    if (percents.isEmpty) return const {};
    final exact = {
      for (final e in percents.entries) e.key: totalCents * e.value / 100,
    };
    final floored = {for (final e in exact.entries) e.key: e.value.floor()};
    var leftover = totalCents - floored.values.fold(0, (a, b) => a + b);
    final byFraction = exact.keys.toList()
      ..sort(
        (a, b) => (exact[b]! - floored[b]!).compareTo(exact[a]! - floored[a]!),
      );
    for (final id in byFraction) {
      if (leftover <= 0) break;
      floored[id] = floored[id]! + 1;
      leftover--;
    }
    return floored;
  }

  static int sum(Map<String, int> shares) =>
      shares.values.fold(0, (a, b) => a + b);

  static double sumPercent(Map<String, double> percents) =>
      percents.values.fold(0.0, (a, b) => a + b);

  /// Returns an error message if [shares] are invalid for [totalCents].
  static String? validate(int totalCents, Map<String, int> shares) {
    if (totalCents <= 0) return 'Enter an amount greater than zero';
    if (shares.isEmpty) return 'Select at least one participant';
    if (shares.values.any((v) => v < 0)) return 'Shares cannot be negative';
    final diff = totalCents - sum(shares);
    if (diff != 0) {
      return diff > 0
          ? 'Shares are ${_fmt(diff)} less than the total'
          : 'Shares are ${_fmt(-diff)} more than the total';
    }
    return null;
  }

  static String? validatePercent(Map<String, double> percents) {
    if (percents.isEmpty) return 'Select at least one participant';
    if (percents.values.any((v) => v < 0)) return 'Percent cannot be negative';
    final total = sumPercent(percents);
    if ((total - 100).abs() > 0.001) {
      return 'Percentages add up to ${total.toStringAsFixed(1)}%, not 100%';
    }
    return null;
  }

  static String _fmt(int cents) =>
      '৳${(cents / 100).toStringAsFixed(cents % 100 == 0 ? 0 : 2)}';
}
