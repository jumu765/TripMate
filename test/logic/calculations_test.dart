import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/core/logic/balance_calculator.dart';
import 'package:tripmate/core/logic/budget_calculator.dart';
import 'package:tripmate/core/logic/split_calculator.dart';
import 'package:tripmate/core/utils/formatters.dart';
import 'package:tripmate/core/utils/validators.dart';
import 'package:tripmate/data/models/expense.dart';
import 'package:tripmate/data/models/settlement.dart';

Expense expense(
  String id,
  String paidBy,
  int amount,
  Map<String, int> shares, {
  SplitMethod method = SplitMethod.custom,
}) => Expense(
  id: id,
  tripId: 't',
  title: id,
  amountCents: amount,
  category: ExpenseCategory.food,
  paidBy: paidBy,
  date: DateTime(2026),
  splitMethod: method,
  shares: shares,
  createdBy: paidBy,
);

Settlement settlement(
  String from,
  String to,
  int amount, [
  SettlementStatus status = SettlementStatus.confirmed,
]) => Settlement(
  id: '$from-$to-$amount-${status.name}',
  tripId: 't',
  fromUserId: from,
  toUserId: to,
  amountCents: amount,
  status: status,
  recordedAt: DateTime(2026),
  recordedBy: from,
);

int net(List<MemberBalance> b, String id) =>
    b.firstWhere((m) => m.userId == id).netCents;

void main() {
  group('Selected-member equal split', () {
    test('only the selected members receive a share', () {
      final shares = SplitCalculator.equal(90000, ['a', 'c']);
      expect(shares, {'a': 45000, 'c': 45000});
      expect(shares.containsKey('b'), isFalse);
    });

    test('a single selected member takes the whole amount', () {
      expect(SplitCalculator.equal(12345, ['b']), {'b': 12345});
    });

    test('one paisa among three: only the first gets it', () {
      expect(SplitCalculator.equal(1, ['a', 'b', 'c']), {
        'a': 1,
        'b': 0,
        'c': 0,
      });
    });

    test('member order decides who absorbs the leftover paisa', () {
      expect(SplitCalculator.equal(100, ['c', 'b', 'a']), {
        'c': 34,
        'b': 33,
        'a': 33,
      });
    });

    test('large amounts split exactly', () {
      const total = 99999999999; // ৳999,999,999.99
      final shares = SplitCalculator.equal(total, ['a', 'b', 'c', 'd', 'e']);
      expect(SplitCalculator.sum(shares), total);
    });

    test('shares never differ by more than one paisa (fuzz)', () {
      final rnd = Random(42);
      for (var i = 0; i < 500; i++) {
        final total = rnd.nextInt(10000000) + 1;
        final ids = List.generate(rnd.nextInt(12) + 1, (j) => 'm$j');
        final shares = SplitCalculator.equal(total, ids);
        expect(SplitCalculator.sum(shares), total);
        final values = shares.values;
        expect(values.reduce(max) - values.reduce(min), lessThanOrEqualTo(1));
      }
    });
  });

  group('Custom amount split', () {
    test('valid when amounts add up exactly', () {
      expect(SplitCalculator.validate(10000, {'a': 2500, 'b': 7500}), isNull);
    });

    test('a member may have a zero share', () {
      expect(SplitCalculator.validate(10000, {'a': 0, 'b': 10000}), isNull);
    });

    test('reports how much is missing', () {
      expect(
        SplitCalculator.validate(10000, {'a': 2500, 'b': 2500}),
        'Shares are ৳50 less than the total',
      );
    });

    test('reports how much is extra, with paisa', () {
      expect(
        SplitCalculator.validate(10000, {'a': 5000, 'b': 5050}),
        'Shares are ৳0.50 more than the total',
      );
    });

    test('rejects a zero or negative total', () {
      expect(
        SplitCalculator.validate(0, {'a': 0}),
        'Enter an amount greater than zero',
      );
      expect(
        SplitCalculator.validate(-100, {'a': -100}),
        'Enter an amount greater than zero',
      );
    });

    test('rejects negative shares even when the sum matches', () {
      expect(
        SplitCalculator.validate(10000, {'a': 12000, 'b': -2000}),
        'Shares cannot be negative',
      );
    });

    test('rejects an empty selection', () {
      expect(
        SplitCalculator.validate(10000, {}),
        'Select at least one participant',
      );
    });
  });

  group('Percentage split', () {
    test('100% to one member', () {
      expect(SplitCalculator.percentage(12345, {'a': 100}), {'a': 12345});
    });

    test('0% members get nothing but are kept in the map', () {
      expect(SplitCalculator.percentage(10000, {'a': 0, 'b': 100}), {
        'a': 0,
        'b': 10000,
      });
    });

    test('fractional percentages round with the largest remainder', () {
      // 33.33 / 33.33 / 33.34 of ৳100.
      final shares = SplitCalculator.percentage(10000, {
        'a': 33.33,
        'b': 33.33,
        'c': 33.34,
      });
      expect(shares, {'a': 3333, 'b': 3333, 'c': 3334});
    });

    test('always sums to the total (fuzz)', () {
      final rnd = Random(7);
      for (var i = 0; i < 500; i++) {
        final total = rnd.nextInt(5000000) + 1;
        final n = rnd.nextInt(8) + 1;
        final raw = List.generate(n, (_) => rnd.nextDouble() + 0.01);
        final sum = raw.reduce((a, b) => a + b);
        final percents = {
          for (var j = 0; j < n; j++) 'm$j': raw[j] * 100 / sum,
        };
        final shares = SplitCalculator.percentage(total, percents);
        expect(SplitCalculator.sum(shares), total);
        expect(shares.values.every((v) => v >= 0), isTrue);
      }
    });

    test('validatePercent boundaries', () {
      expect(SplitCalculator.validatePercent({'a': 50, 'b': 50}), isNull);
      expect(
        SplitCalculator.validatePercent({'a': 33.3333, 'b': 66.6667}),
        isNull,
      );
      expect(
        SplitCalculator.validatePercent({'a': 50, 'b': 49.9}),
        'Percentages add up to 99.9%, not 100%',
      );
      expect(
        SplitCalculator.validatePercent({'a': 101}),
        'Percentages add up to 101.0%, not 100%',
      );
      expect(
        SplitCalculator.validatePercent({'a': 120, 'b': -20}),
        'Percent cannot be negative',
      );
      expect(
        SplitCalculator.validatePercent({}),
        'Select at least one participant',
      );
    });
  });

  group('Decimal rounding and money parsing', () {
    test('parses whole, decimal and formatted input exactly', () {
      expect(Money.parse('0'), 0);
      expect(Money.parse('250'), 25000);
      expect(Money.parse('250.5'), 25050);
      expect(Money.parse('250.05'), 25005);
      expect(Money.parse('.5'), 50);
      expect(Money.parse('5.'), 500);
      expect(Money.parse(' ৳1,250.75 '), 125075);
      expect(Money.parse('-20'), -2000);
    });

    test('no floating-point drift on tricky values', () {
      // 1.005 * 100 = 100.49999… in floating point; 0.29 * 100 = 28.999…
      expect(Money.parse('0.29'), 29);
      expect(Money.parse('1.10'), 110);
      expect(Money.parse('4.35'), 435);
      expect(Money.parse('9999999999.99'), 999999999999);
    });

    test('rejects invalid input instead of rounding it', () {
      for (final bad in [
        '',
        ' ',
        '.',
        'abc',
        '12.345',
        '1e3',
        'NaN',
        'Infinity',
        '1.2.3',
        '--5',
        '12a',
      ]) {
        expect(Money.parse(bad), isNull, reason: '"$bad"');
      }
    });

    test('format shows paisa only when present', () {
      expect(Money.format(125000), '৳1,250');
      expect(Money.format(125075), '৳1,250.75');
      expect(Money.format(-505), '-৳5.05');
      expect(Money.format(500, signed: true), '+৳5');
      expect(Money.format(0, signed: true), '৳0');
    });

    test('toInput round-trips through parse', () {
      for (final cents in [0, 1, 10, 99, 100, 12345, 100000000]) {
        expect(Money.parse(Money.toInput(cents)), cents);
      }
    });
  });

  group('Member contributions and net balances', () {
    // a paid ৳300 split a/b/c equally; b paid ৳100 for a and b only;
    // c paid ৳60 as a custom split (a 10, c 50).
    final expenses = [
      expense('e1', 'a', 30000, SplitCalculator.equal(30000, ['a', 'b', 'c'])),
      expense('e2', 'b', 10000, SplitCalculator.equal(10000, ['a', 'b'])),
      expense('e3', 'c', 6000, {'a': 1000, 'c': 5000}),
    ];

    test('paid totals are each member\'s contributions', () {
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b', 'c', 'd'],
        expenses: expenses,
        settlements: [],
      );
      final paid = {for (final m in b) m.userId: m.paidCents};
      expect(paid, {'a': 30000, 'b': 10000, 'c': 6000, 'd': 0});
    });

    test('shares, nets, and a member with no expenses', () {
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b', 'c', 'd'],
        expenses: expenses,
        settlements: [],
      );
      final share = {for (final m in b) m.userId: m.shareCents};
      expect(share, {'a': 16000, 'b': 15000, 'c': 15000, 'd': 0});
      expect(net(b, 'a'), 14000);
      expect(net(b, 'b'), -5000);
      expect(net(b, 'c'), -9000);
      expect(net(b, 'd'), 0);
      expect(b.firstWhere((m) => m.userId == 'd').isSettled, isTrue);
      expect(b.fold(0, (s, m) => s + m.netCents), 0);
    });

    test('a payer who is not a participant is still credited', () {
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b'],
        expenses: [
          expense('x', 'a', 5000, {'b': 5000}),
        ],
        settlements: [],
      );
      expect(net(b, 'a'), 5000);
      expect(net(b, 'b'), -5000);
    });

    test('no expenses means everyone is settled', () {
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b'],
        expenses: [],
        settlements: [],
      );
      expect(b.every((m) => m.isSettled), isTrue);
      expect(BalanceCalculator.suggest(b), isEmpty);
    });

    test('pending and rejected settlements do not change balances', () {
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b', 'c'],
        expenses: expenses,
        settlements: [
          settlement('b', 'a', 5000, SettlementStatus.pending),
          settlement('c', 'a', 9000, SettlementStatus.rejected),
        ],
      );
      expect(net(b, 'a'), 14000);
    });

    test('a partial confirmed settlement reduces both sides', () {
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b', 'c'],
        expenses: expenses,
        settlements: [settlement('c', 'a', 4000)],
      );
      expect(net(b, 'a'), 10000);
      expect(net(b, 'c'), -5000);
      expect(b.fold(0, (s, m) => s + m.netCents), 0);
    });

    test('overpaying a settlement flips the direction', () {
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b'],
        expenses: [
          expense('x', 'a', 10000, {'a': 5000, 'b': 5000}),
        ],
        settlements: [settlement('b', 'a', 7000)],
      );
      expect(net(b, 'a'), -2000);
      expect(net(b, 'b'), 2000);
    });
  });

  group('Settlement suggestions', () {
    List<MemberBalance> apply(
      List<String> ids,
      List<Expense> e,
      List<SettlementSuggestion> s,
    ) => BalanceCalculator.balances(
      memberIds: ids,
      expenses: e,
      settlements: [
        for (final x in s) settlement(x.fromUserId, x.toUserId, x.amountCents),
      ],
    );

    test('two people: one transfer of the exact debt', () {
      final e = [
        expense('x', 'a', 10001, SplitCalculator.equal(10001, ['a', 'b'])),
      ];
      final b = BalanceCalculator.balances(
        memberIds: ['a', 'b'],
        expenses: e,
        settlements: [],
      );
      final s = BalanceCalculator.suggest(b);
      expect(s, hasLength(1));
      expect(s.single.fromUserId, 'b');
      expect(s.single.toUserId, 'a');
      expect(s.single.amountCents, 5000);
    });

    test('suggestions always settle everyone in at most n-1 transfers '
        '(fuzz)', () {
      final rnd = Random(2026);
      for (var round = 0; round < 200; round++) {
        final ids = List.generate(rnd.nextInt(7) + 2, (j) => 'm$j');
        final e = <Expense>[];
        for (var k = 0; k < rnd.nextInt(10) + 1; k++) {
          final total = rnd.nextInt(2000000) + 1;
          final who = (ids.toList()..shuffle(rnd)).take(
            rnd.nextInt(ids.length) + 1,
          );
          e.add(
            expense(
              'e$k',
              ids[rnd.nextInt(ids.length)],
              total,
              SplitCalculator.equal(total, who.toList()),
            ),
          );
        }
        final before = BalanceCalculator.balances(
          memberIds: ids,
          expenses: e,
          settlements: [],
        );
        final s = BalanceCalculator.suggest(before);
        expect(s.length, lessThanOrEqualTo(ids.length - 1));
        expect(s.every((x) => x.amountCents > 0), isTrue);
        expect(s.every((x) => x.fromUserId != x.toUserId), isTrue);
        final after = apply(ids, e, s);
        expect(after.every((m) => m.isSettled), isTrue, reason: 'round $round');
      }
    });
  });

  group('Budget calculations', () {
    final spentThree = [
      expense('a', 'a', 4000, {'a': 4000}),
      expense('b', 'a', 3500, {'a': 3500}),
      expense('c', 'a', 2500, {'a': 2500}),
    ];

    test('within budget', () {
      final s = BudgetSummary.of(20000, spentThree);
      expect(s.spentCents, 10000);
      expect(s.hasBudget, isTrue);
      expect(s.isOver, isFalse);
      expect(s.remainingCents, 10000);
      expect(s.overByCents, 0);
      expect(s.usedFraction, 0.5);
      expect(s.usedPercent, 50);
    });

    test('exactly on budget is not over', () {
      final s = BudgetSummary.of(10000, spentThree);
      expect(s.isOver, isFalse);
      expect(s.remainingCents, 0);
      expect(s.usedPercent, 100);
    });

    test('over budget', () {
      final s = BudgetSummary.of(8000, spentThree);
      expect(s.isOver, isTrue);
      expect(s.overByCents, 2000);
      expect(s.remainingCents, 0);
      expect(s.usedFraction, 1.25);
      expect(s.usedPercent, 125);
    });

    test('no budget set never divides by zero', () {
      final s = BudgetSummary.of(0, spentThree);
      expect(s.hasBudget, isFalse);
      expect(s.isOver, isFalse);
      expect(s.usedFraction, 0);
      expect(s.usedPercent, 0);
      expect(s.remainingCents, 0);
    });

    test('no expenses', () {
      final s = BudgetSummary.of(5000, const []);
      expect(s.spentCents, 0);
      expect(s.remainingCents, 5000);
      expect(s.usedPercent, 0);
    });

    test('per-person budget rounds down and guards zero members', () {
      const s = BudgetSummary(budgetCents: 1000000, spentCents: 0);
      expect(s.perPerson(3), 333333);
      expect(s.perPerson(0), 1000000);
      expect(s.perPerson(-1), 1000000);
    });
  });

  group('Input validation', () {
    test('email', () {
      expect(Validators.email('ayaan@tripmate.dev'), isNull);
      expect(Validators.email('  ayaan@tripmate.dev  '), isNull);
      expect(Validators.email(''), 'Email is required');
      expect(Validators.email(null), 'Email is required');
      for (final bad in ['ayaan', 'a@b', 'a@b.c', '@x.com', 'a b@x.com']) {
        expect(
          Validators.email(bad),
          'Enter a valid email address',
          reason: bad,
        );
      }
    });

    test('password', () {
      expect(Validators.password('TripMate2026'), isNull);
      expect(Validators.password('abcdefg1'), isNull); // exactly 8
      expect(Validators.password('abcdef1'), 'Use at least 8 characters');
      expect(
        Validators.password('abcdefgh'),
        'Include at least one letter and one number',
      );
      expect(
        Validators.password('12345678'),
        'Include at least one letter and one number',
      );
      expect(Validators.password(''), 'Password is required');
    });

    test('password strength', () {
      expect(passwordStrength(''), 0);
      expect(passwordStrength('abcdefgh'), 1);
      expect(passwordStrength('Abcdefgh'), 2);
      expect(passwordStrength('Abcdefgh1!xyz'), 4);
    });

    test('name, required and phone', () {
      expect(Validators.name('Ayaan'), isNull);
      expect(Validators.name(' A '), 'Name is too short');
      expect(Validators.name('   '), 'Name is required');
      expect(Validators.required('x', 'Title'), isNull);
      expect(Validators.required(' ', 'Title'), 'Title is required');
      expect(Validators.phone(''), isNull);
      expect(Validators.phone('+880 1711-000000'), isNull);
      expect(Validators.phone('1234567'), 'Enter a valid phone number');
      expect(
        Validators.phone('1234567890123456'),
        'Enter a valid phone number',
      );
    });

    test('amount: normal, boundary and invalid', () {
      expect(Validators.amount('250'), isNull);
      expect(Validators.amount('0.01'), isNull);
      expect(Validators.amount('1,000,000,000'), isNull); // the maximum
      expect(Validators.amount('1000000000.01'), 'Amount is too large');
      expect(Validators.amount('0'), 'Amount must be greater than zero');
      expect(Validators.amount('0', allowZero: true), isNull);
      expect(Validators.amount('-5'), 'Amount cannot be negative');
      expect(Validators.amount(''), 'Amount is required');
      expect(Validators.amount('abc'), 'Enter a valid amount');
      expect(Validators.amount('1e3'), 'Enter a valid amount');
      expect(Validators.amount('12.345'), 'Use at most 2 decimal places');
      expect(Validators.optionalAmount(''), isNull);
      expect(Validators.optionalAmount('0'), isNull);
      expect(Validators.optionalAmount('x'), 'Enter a valid amount');
    });
  });
}
