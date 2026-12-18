enum SettlementStatus {
  /// Recorded by one side, waiting for the receiver to confirm.
  pending('Awaiting confirmation'),

  /// Receiver confirmed the money arrived. Counts toward balances.
  confirmed('Confirmed'),

  /// Receiver said the payment did not arrive.
  rejected('Disputed');

  const SettlementStatus(this.label);
  final String label;
}

const settlementMethods = ['Cash', 'bKash', 'Nagad', 'Bank transfer', 'Other'];

/// A record that one member paid another back. Mirrors `settlements`.
///
/// A settlement is only a record that members *say* a repayment happened;
/// TripMate does not move money.
class Settlement {
  const Settlement({
    required this.id,
    required this.tripId,
    required this.fromUserId,
    required this.toUserId,
    required this.amountCents,
    required this.status,
    required this.recordedAt,
    required this.recordedBy,
    this.method = 'Cash',
    this.note = '',
    this.resolvedAt,
  });

  final String id;
  final String tripId;
  final String fromUserId;
  final String toUserId;
  final int amountCents;
  final SettlementStatus status;
  final DateTime recordedAt;
  final String recordedBy;
  final String method;
  final String note;
  final DateTime? resolvedAt;

  Settlement copyWith({SettlementStatus? status, DateTime? resolvedAt}) {
    return Settlement(
      id: id,
      tripId: tripId,
      fromUserId: fromUserId,
      toUserId: toUserId,
      amountCents: amountCents,
      status: status ?? this.status,
      recordedAt: recordedAt,
      recordedBy: recordedBy,
      method: method,
      note: note,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }
}
