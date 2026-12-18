import '../../data/models/expense.dart';
import '../../data/models/settlement.dart';

/// One member's financial position in a trip.
class MemberBalance {
  const MemberBalance({
    required this.userId,
    required this.paidCents,
    required this.shareCents,
    required this.sentCents,
    required this.receivedCents,
  });

  final String userId;

  /// Total this member paid for shared expenses.
  final int paidCents;

  /// This member's total share of all expenses.
  final int shareCents;

  /// Confirmed settlements this member paid to others.
  final int sentCents;

  /// Confirmed settlements this member received from others.
  final int receivedCents;

  /// Positive: the group owes this member. Negative: this member owes.
  int get netCents => paidCents - shareCents + sentCents - receivedCents;

  bool get isSettled => netCents == 0;
}

/// A suggested repayment that would help settle the trip.
class SettlementSuggestion {
  const SettlementSuggestion({
    required this.fromUserId,
    required this.toUserId,
    required this.amountCents,
  });

  final String fromUserId;
  final String toUserId;
  final int amountCents;
}

/// Derives balances from expenses and confirmed settlements.
///
/// Balances are never stored; they are always recalculated from the source
/// records, as recommended in the project plan.
abstract final class BalanceCalculator {
  static List<MemberBalance> balances({
    required List<String> memberIds,
    required List<Expense> expenses,
    required List<Settlement> settlements,
  }) {
    final ids = <String>{...memberIds};
    for (final e in expenses) {
      ids
        ..add(e.paidBy)
        ..addAll(e.shares.keys);
    }

    final paid = {for (final id in ids) id: 0};
    final share = {for (final id in ids) id: 0};
    final sent = {for (final id in ids) id: 0};
    final received = {for (final id in ids) id: 0};

    for (final e in expenses) {
      paid[e.paidBy] = paid[e.paidBy]! + e.amountCents;
      e.shares.forEach((id, cents) => share[id] = share[id]! + cents);
    }
    for (final s in settlements) {
      if (s.status != SettlementStatus.confirmed) continue;
      sent[s.fromUserId] = (sent[s.fromUserId] ?? 0) + s.amountCents;
      received[s.toUserId] = (received[s.toUserId] ?? 0) + s.amountCents;
    }

    return [
      for (final id in ids)
        MemberBalance(
          userId: id,
          paidCents: paid[id]!,
          shareCents: share[id]!,
          sentCents: sent[id] ?? 0,
          receivedCents: received[id] ?? 0,
        ),
    ];
  }

  /// Greedy "largest debtor pays largest creditor" algorithm. Produces at
  /// most n-1 transfers for n members with non-zero balances.
  static List<SettlementSuggestion> suggest(List<MemberBalance> balances) {
    final creditors = [
      for (final b in balances)
        if (b.netCents > 0) _Entry(b.userId, b.netCents),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    final debtors = [
      for (final b in balances)
        if (b.netCents < 0) _Entry(b.userId, -b.netCents),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final result = <SettlementSuggestion>[];
    var ci = 0;
    var di = 0;
    while (ci < creditors.length && di < debtors.length) {
      final c = creditors[ci];
      final d = debtors[di];
      final amount = c.amount < d.amount ? c.amount : d.amount;
      if (amount > 0) {
        result.add(
          SettlementSuggestion(
            fromUserId: d.userId,
            toUserId: c.userId,
            amountCents: amount,
          ),
        );
      }
      c.amount -= amount;
      d.amount -= amount;
      if (c.amount == 0) ci++;
      if (d.amount == 0) di++;
    }
    return result;
  }
}

class _Entry {
  _Entry(this.userId, this.amount);
  final String userId;
  int amount;
}
