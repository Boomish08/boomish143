import '../../core/utils/date_x.dart';
import '../../core/utils/formatters.dart';
import 'booking_category.dart';
import 'payment.dart';
import 'payment_status.dart';

/// Tolerance for comparing money values stored as doubles.
const double kMoneyEpsilon = 0.005;

double roundMoney(num value) => (value * 100).round() / 100;

/// A booking with its payment history and derived balance / status.
class Booking {
  const Booking({
    this.id,
    required this.clientName,
    this.clientPhone,
    this.eventTitle,
    required this.category,
    required this.eventDate,
    required this.dueDate,
    required this.totalPrice,
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
    this.payments = const [],
  });

  final int? id;
  final String clientName;
  final String? clientPhone;

  /// Optional event name or package, e.g. "Grand Ballroom Wedding".
  final String? eventTitle;
  final BookingCategory category;

  /// Local midnight of the event day.
  final DateTime eventDate;

  /// Local midnight of the payment deadline.
  final DateTime dueDate;
  final double totalPrice;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Payment> payments;

  double get totalPaid {
    final sum = payments.fold<double>(
      0,
      (total, payment) => total + payment.amount,
    );
    return roundMoney(sum);
  }

  double get advancePaid {
    final sum = payments
        .where((payment) => payment.isAdvance)
        .fold<double>(0, (total, payment) => total + payment.amount);
    return roundMoney(sum);
  }

  /// Automatically calculated balance: total price minus received payments.
  double get remainingBalance {
    final raw = roundMoney(totalPrice - totalPaid);
    return raw <= kMoneyEpsilon ? 0 : raw;
  }

  bool get isFullyPaid => remainingBalance <= kMoneyEpsilon;

  double get paidFraction {
    if (totalPrice <= 0) return 0;
    return (totalPaid / totalPrice).clamp(0.0, 1.0);
  }

  PaymentStatus statusOn(DateTime today) {
    if (isFullyPaid) return PaymentStatus.paid;
    if (dueDate.isBeforeDate(today)) return PaymentStatus.overdue;
    if (totalPaid > kMoneyEpsilon) return PaymentStatus.partiallyPaid;
    return PaymentStatus.unpaid;
  }

  String get displayTitle {
    final title = eventTitle?.trim();
    if (title != null && title.isNotEmpty) return title;
    return '${category.label} booking';
  }

  /// Payments newest first, for the history timeline.
  List<Payment> get paymentsNewestFirst {
    final sorted = [...payments];
    sorted.sort((a, b) {
      final byDate = b.paidOn.compareTo(a.paidOn);
      if (byDate != 0) return byDate;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
    return sorted;
  }

  Booking copyWith({
    int? id,
    String? clientName,
    Object? clientPhone = _sentinel,
    Object? eventTitle = _sentinel,
    BookingCategory? category,
    DateTime? eventDate,
    DateTime? dueDate,
    double? totalPrice,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<Payment>? payments,
  }) {
    return Booking(
      id: id ?? this.id,
      clientName: clientName ?? this.clientName,
      clientPhone: identical(clientPhone, _sentinel)
          ? this.clientPhone
          : clientPhone as String?,
      eventTitle: identical(eventTitle, _sentinel)
          ? this.eventTitle
          : eventTitle as String?,
      category: category ?? this.category,
      eventDate: eventDate ?? this.eventDate,
      dueDate: dueDate ?? this.dueDate,
      totalPrice: totalPrice ?? this.totalPrice,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      payments: payments ?? this.payments,
    );
  }

  Map<String, Object?> toDbMap({bool includeId = false}) => {
    if (includeId && id != null) 'id': id,
    'client_name': clientName,
    'client_phone': clientPhone,
    'event_title': eventTitle,
    'category': category.name,
    'event_date': eventDate.dateOnly.millisecondsSinceEpoch,
    'due_date': dueDate.dateOnly.millisecondsSinceEpoch,
    'total_price': totalPrice,
    'notes': notes,
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  Map<String, Object?> toBackupJson() => {
    'id': id,
    'clientName': clientName,
    'clientPhone': clientPhone,
    'eventTitle': eventTitle,
    'category': category.name,
    'eventDate': AppFormatters.isoDate(eventDate),
    'dueDate': AppFormatters.isoDate(dueDate),
    'totalPrice': totalPrice,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'payments': payments.map((payment) => payment.toBackupJson()).toList(),
  };

  factory Booking.fromDbMap(
    Map<String, Object?> map, {
    List<Payment> payments = const [],
  }) {
    return Booking(
      id: map['id'] as int?,
      clientName: map['client_name'] as String,
      clientPhone: map['client_phone'] as String?,
      eventTitle: map['event_title'] as String?,
      category: BookingCategoryX.fromName(
        map['category'] as String? ?? 'other',
      ),
      eventDate: DateTime.fromMillisecondsSinceEpoch(map['event_date'] as int)
          .dateOnly,
      dueDate: DateTime.fromMillisecondsSinceEpoch(map['due_date'] as int)
          .dateOnly,
      totalPrice: (map['total_price'] as num).toDouble(),
      notes: map['notes'] as String? ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      payments: List.unmodifiable(payments),
    );
  }
}

/// Criteria applied on the Bookings screen.
class BookingFilter {
  const BookingFilter({
    this.query = '',
    this.category,
    this.status,
    this.eventFrom,
    this.eventTo,
  });

  final String query;
  final BookingCategory? category;
  final PaymentStatus? status;
  final DateTime? eventFrom;
  final DateTime? eventTo;

  bool get hasDateRange => eventFrom != null || eventTo != null;

  int get activeFilterCount =>
      (category != null ? 1 : 0) +
      (status != null ? 1 : 0) +
      (hasDateRange ? 1 : 0);

  bool get isEmpty =>
      query.trim().isEmpty &&
      category == null &&
      status == null &&
      !hasDateRange;

  bool matches(Booking booking, DateTime today) {
    final needle = query.trim().toLowerCase();
    if (needle.isNotEmpty) {
      final haystack = [
        booking.clientName,
        booking.eventTitle ?? '',
        booking.clientPhone ?? '',
      ].join(' ').toLowerCase();
      if (!haystack.contains(needle)) return false;
    }
    if (category != null && booking.category != category) return false;
    if (status != null && booking.statusOn(today) != status) return false;
    if (eventFrom != null && booking.eventDate.isBefore(eventFrom!.dateOnly)) {
      return false;
    }
    if (eventTo != null && booking.eventDate.isAfter(eventTo!.dateOnly)) {
      return false;
    }
    return true;
  }

  BookingFilter copyWith({
    String? query,
    Object? category = _sentinel,
    Object? status = _sentinel,
    Object? eventFrom = _sentinel,
    Object? eventTo = _sentinel,
  }) {
    return BookingFilter(
      query: query ?? this.query,
      category: identical(category, _sentinel)
          ? this.category
          : category as BookingCategory?,
      status: identical(status, _sentinel)
          ? this.status
          : status as PaymentStatus?,
      eventFrom: identical(eventFrom, _sentinel)
          ? this.eventFrom
          : eventFrom as DateTime?,
      eventTo: identical(eventTo, _sentinel)
          ? this.eventTo
          : eventTo as DateTime?,
    );
  }
}

const Object _sentinel = Object();
