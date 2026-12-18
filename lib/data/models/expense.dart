enum ExpenseCategory {
  food('Food & Drinks'),
  transport('Transport'),
  accommodation('Accommodation'),
  activities('Activities'),
  tickets('Tickets & Fees'),
  shopping('Shopping'),
  other('Other');

  const ExpenseCategory(this.label);
  final String label;
}

enum SplitMethod {
  equal('Equal', 'Split evenly between selected members'),
  custom('Amounts', 'Enter an exact amount for each member'),
  percentage('Percent', 'Assign a percentage to each member');

  const SplitMethod(this.label, this.description);
  final String label;
  final String description;
}

/// A shared trip expense. Mirrors `expenses`; [shares] mirrors
/// `expense_splits` (user id → share in paisa).
class Expense {
  const Expense({
    required this.id,
    required this.tripId,
    required this.title,
    required this.amountCents,
    required this.category,
    required this.paidBy,
    required this.date,
    required this.splitMethod,
    required this.shares,
    required this.createdBy,
    this.notes = '',
    this.receiptPath,
    this.hasMockReceipt = false,
    this.receiptId,
    this.percents = const {},
  });

  final String id;
  final String tripId;
  final String title;
  final int amountCents;
  final ExpenseCategory category;
  final String paidBy;
  final DateTime date;
  final SplitMethod splitMethod;
  final Map<String, int> shares;
  final String createdBy;
  final String notes;

  /// The receipt image: a local file path or a signed `https` URL.
  final String? receiptPath;

  /// Sample data flag so demo expenses can show a receipt placeholder.
  final bool hasMockReceipt;

  /// Row id of the stored receipt (backend mode).
  final String? receiptId;

  /// Percent per participant for percentage splits loaded from the
  /// backend (user id → percent). Empty for other methods.
  final Map<String, double> percents;

  List<String> get participantIds => shares.keys.toList();
  bool get hasReceipt => receiptPath != null || hasMockReceipt;
  int shareOf(String userId) => shares[userId] ?? 0;

  Expense copyWith({
    String? title,
    int? amountCents,
    ExpenseCategory? category,
    String? paidBy,
    DateTime? date,
    SplitMethod? splitMethod,
    Map<String, int>? shares,
    String? notes,
    String? receiptPath,
    bool clearReceipt = false,
  }) {
    return Expense(
      id: id,
      tripId: tripId,
      title: title ?? this.title,
      amountCents: amountCents ?? this.amountCents,
      category: category ?? this.category,
      paidBy: paidBy ?? this.paidBy,
      date: date ?? this.date,
      splitMethod: splitMethod ?? this.splitMethod,
      shares: shares ?? this.shares,
      createdBy: createdBy,
      notes: notes ?? this.notes,
      receiptPath: clearReceipt ? null : (receiptPath ?? this.receiptPath),
      hasMockReceipt: clearReceipt ? false : hasMockReceipt,
      receiptId: clearReceipt ? null : receiptId,
      percents: percents,
    );
  }
}
