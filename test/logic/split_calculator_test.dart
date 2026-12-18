import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/core/logic/split_calculator.dart';
import 'package:tripmate/core/utils/formatters.dart';

void main() {
  group('SplitCalculator.equal', () {
    test('৳1000 among 4 gives ৳250 each', () {
      final s = SplitCalculator.equal(100000, ['a', 'b', 'c', 'd']);
      expect(s.values, everyElement(25000));
      expect(SplitCalculator.sum(s), 100000);
    });

    test('৳1001 among 4 sums exactly, leftover paisa to the first members', () {
      final s = SplitCalculator.equal(100100, ['a', 'b', 'c', 'd']);
      expect(SplitCalculator.sum(s), 100100);
      expect(s['a'], 25025);
      expect(s['d'], 25025);
    });

    test('৳1000 among 3 gives 333.34 / 333.33 / 333.33', () {
      final s = SplitCalculator.equal(100000, ['a', 'b', 'c']);
      expect(s, {'a': 33334, 'b': 33333, 'c': 33333});
    });

    test('odd paisa remainder goes to earliest participants', () {
      final s = SplitCalculator.equal(10, ['a', 'b', 'c']);
      expect(s, {'a': 4, 'b': 3, 'c': 3});
    });

    test('no participants gives an empty split', () {
      expect(SplitCalculator.equal(1000, []), isEmpty);
    });
  });

  group('SplitCalculator.percentage', () {
    test('50/30/20 of ৳1000', () {
      final s = SplitCalculator.percentage(100000, {'a': 50, 'b': 30, 'c': 20});
      expect(s, {'a': 50000, 'b': 30000, 'c': 20000});
    });

    test('thirds always sum to the exact total', () {
      final s = SplitCalculator.percentage(100000, {
        'a': 100 / 3,
        'b': 100 / 3,
        'c': 100 / 3,
      });
      expect(SplitCalculator.sum(s), 100000);
    });

    test('validatePercent rejects totals other than 100', () {
      expect(SplitCalculator.validatePercent({'a': 60, 'b': 30}), isNotNull);
      expect(SplitCalculator.validatePercent({'a': 60, 'b': 40}), isNull);
    });
  });

  group('SplitCalculator.validate', () {
    test('accepts exact custom shares', () {
      expect(SplitCalculator.validate(1000, {'a': 600, 'b': 400}), isNull);
    });

    test('rejects shares that do not add up', () {
      expect(SplitCalculator.validate(1000, {'a': 600, 'b': 300}), isNotNull);
    });
  });

  group('Money', () {
    test('parse and format round-trip', () {
      expect(Money.parse('1,234.50'), 123450);
      expect(Money.parse(''), isNull);
      expect(Money.format(123450), contains('1,234.50'));
    });
  });
}
