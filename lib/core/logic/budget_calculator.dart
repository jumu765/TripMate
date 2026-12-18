import '../../data/models/expense.dart';

/// A trip's budget position, derived from its budget and its expenses.
///
/// All amounts are integer paisa. A budget of zero means "no budget set":
/// nothing is ever "over" it and the used fraction is zero.
class BudgetSummary {
  const BudgetSummary({required this.budgetCents, required this.spentCents});

  /// Sums [expenses] against [budgetCents].
  factory BudgetSummary.of(int budgetCents, Iterable<Expense> expenses) =>
      BudgetSummary(budgetCents: budgetCents, spentCents: totalSpent(expenses));

  final int budgetCents;
  final int spentCents;

  static int totalSpent(Iterable<Expense> expenses) =>
      expenses.fold(0, (a, e) => a + e.amountCents);

  bool get hasBudget => budgetCents > 0;

  bool get isOver => hasBudget && spentCents > budgetCents;

  /// Money left before the budget is reached (never negative).
  int get remainingCents =>
      hasBudget && spentCents < budgetCents ? budgetCents - spentCents : 0;

  /// How far over budget spending is (zero when within budget).
  int get overByCents => isOver ? spentCents - budgetCents : 0;

  /// Spent / budget, for progress bars. May exceed 1 when over budget.
  double get usedFraction => hasBudget ? spentCents / budgetCents : 0;

  /// Rounded percentage of the budget used.
  int get usedPercent => (usedFraction * 100).round();

  /// Budget per member, rounded down to whole paisa.
  int perPerson(int memberCount) =>
      budgetCents ~/ (memberCount < 1 ? 1 : memberCount);
}
