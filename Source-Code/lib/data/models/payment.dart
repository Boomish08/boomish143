/// A single payment received against a booking.
class Payment {
  const Payment({
    this.id,
    required this.bookingId,
    required this.amount,
    required this.paidOn,
    required this.label,
    this.note,
    required this.createdAt,
  });

  static const String advanceLabel = 'Advance payment';
  static const String paymentLabel = 'Payment';

  final int? id;
  final int bookingId;
  final double amount;

  /// Date the money was received (local midnight).
  final DateTime paidOn;

  /// e.g. "Advance payment" or "Payment".
  final String label;

  /// Optional reference, method or note for this payment.
  final String? note;
  final DateTime createdAt;

  bool get isAdvance => label == advanceLabel;

  Payment copyWith({
    int? id,
    int? bookingId,
    double? amount,
    DateTime? paidOn,
    String? label,
    Object? note = _sentinel,
    DateTime? createdAt,
  }) {
    return Payment(
      id: id ?? this.id,
      bookingId: bookingId ?? this.bookingId,
      amount: amount ?? this.amount,
      paidOn: paidOn ?? this.paidOn,
      label: label ?? this.label,
      note: identical(note, _sentinel) ? this.note : note as String?,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toDbMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'booking_id': bookingId,
    'amount': amount,
    'paid_on': paidOn.millisecondsSinceEpoch,
    'label': label,
    'note': note,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory Payment.fromDbMap(Map<String, Object?> map) {
    return Payment(
      id: map['id'] as int?,
      bookingId: map['booking_id'] as int,
      amount: (map['amount'] as num).toDouble(),
      paidOn: DateTime.fromMillisecondsSinceEpoch(map['paid_on'] as int),
      label: map['label'] as String? ?? paymentLabel,
      note: map['note'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }

  Map<String, Object?> toBackupJson() => {
    'id': id,
    'bookingId': bookingId,
    'amount': amount,
    'paidOn': _dateOnlyIso(paidOn),
    'label': label,
    'note': note,
    'createdAt': createdAt.toIso8601String(),
  };

  static String _dateOnlyIso(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

const Object _sentinel = Object();
