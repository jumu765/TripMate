import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/core/logic/balance_calculator.dart';
import 'package:tripmate/core/logic/split_calculator.dart';
import 'package:tripmate/data/models/expense.dart';
import 'package:tripmate/data/models/settlement.dart';

const members = ['m1', 'm2', 'm3', 'm4', 'm5'];

Expense expense(String id, String paidBy, int amount) => Expense(
  id: id,
  tripId: 't',
  title: id,
  amountCents: amount,
  category: ExpenseCategory.food,
  paidBy: paidBy,
  date: DateTime(2026),
  splitMethod: SplitMethod.equal,
  shares: SplitCalculator.equal(amount, members),
  createdBy: paidBy,
);

Settlement settlement(
  String from,
  String to,
  int amount,
  SettlementStatus status,
) => Settlement(
  id: '$from-$to-${status.name}',
  tripId: 't',
  fromUserId: from,
  toUserId: to,
  amountCents: amount,
  status: status,
  recordedAt: DateTime(2026),
  recordedBy: from,
);

void main() {
  // Five members share ৳15,000 equally (৳3,000 each).
  // M1 paid ৳8,000, M2 ৳4,000, M3 ৳3,000; M4 and M5 paid nothing.
  final expenses = [
    expense('e1', 'm1', 800000),
    expense('e2', 'm2', 400000),
    expense('e3', 'm3', 300000),
  ];

  test('net balances are paid minus share and sum to zero', () {
    final b = BalanceCalculator.balances(
      memberIds: members,
      expenses: expenses,
      settlements: const [],
    );
    final net = {for (final x in b) x.userId: x.netCents};
    expect(net, {
      'm1': 500000,
      'm2': 100000,
      'm3': 0,
      'm4': -300000,
      'm5': -300000,
    });
    expect(net.values.reduce((a, c) => a + c), 0);
  });

  test('suggestions settle everyone with the expected payments', () {
    final s = BalanceCalculator.suggest(
      BalanceCalculator.balances(
        memberIds: members,
        expenses: expenses,
        settlements: const [],
      ),
    );
    expect(s.map((x) => (x.fromUserId, x.toUserId, x.amountCents)).toList(), [
      ('m4', 'm1', 300000),
      ('m5', 'm1', 200000),
      ('m5', 'm2', 100000),
    ]);
  });

  test('only confirmed settlements change balances', () {
    final b = BalanceCalculator.balances(
      memberIds: members,
      expenses: expenses,
      settlements: [
        settlement('m4', 'm1', 300000, SettlementStatus.confirmed),
        settlement('m5', 'm1', 200000, SettlementStatus.pending),
        settlement('m5', 'm2', 100000, SettlementStatus.rejected),
      ],
    );
    final net = {for (final x in b) x.userId: x.netCents};
    expect(net['m4'], 0);
    expect(net['m1'], 200000);
    expect(net['m5'], -300000);
    expect(net.values.reduce((a, c) => a + c), 0);

    final s = BalanceCalculator.suggest(b);
    expect(s.length, 2);
    expect(s.every((x) => x.fromUserId == 'm5'), isTrue);
  });

  test('a fully settled group needs no payments', () {
    final b = BalanceCalculator.balances(
      memberIds: members,
      expenses: expenses,
      settlements: [
        settlement('m4', 'm1', 300000, SettlementStatus.confirmed),
        settlement('m5', 'm1', 200000, SettlementStatus.confirmed),
        settlement('m5', 'm2', 100000, SettlementStatus.confirmed),
      ],
    );
    expect(b.every((x) => x.netCents == 0), isTrue);
    expect(BalanceCalculator.suggest(b), isEmpty);
  });
}
