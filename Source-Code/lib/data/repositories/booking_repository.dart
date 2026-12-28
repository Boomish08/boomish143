import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_x.dart';
import '../models/booking.dart';
import '../models/payment.dart';
import 'app_database.dart';

class BookingNotFoundException implements Exception {
  const BookingNotFoundException();
  @override
  String toString() => 'Booking not found.';
}

class BookingValidationException implements Exception {
  const BookingValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}

class PaymentException implements Exception {
  const PaymentException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Offline-first persistence for bookings, payments and settings.
class BookingRepository {
  BookingRepository(this._database);

  final AppDatabase _database;

  Future<List<Booking>> getAllBookings() async {
    final db = await _database.database;
    final bookingRows = await db.query(
      'bookings',
      orderBy: 'event_date ASC, id ASC',
    );
    final paymentRows = await db.query(
      'payments',
      orderBy: 'paid_on ASC, id ASC',
    );

    final paymentsByBooking = <int, List<Payment>>{};
    for (final row in paymentRows) {
      final payment = Payment.fromDbMap(row);
      paymentsByBooking
          .putIfAbsent(payment.bookingId, () => <Payment>[])
          .add(payment);
    }

    return bookingRows
        .map((row) {
          final id = row['id'] as int;
          return Booking.fromDbMap(
            row,
            payments: paymentsByBooking[id] ?? const [],
          );
        })
        .toList(growable: false);
  }

  Future<int> createBooking({
    required Booking booking,
    required double advanceAmount,
  }) async {
    if (booking.totalPrice <= 0) {
      throw const BookingValidationException(
        'Total price must be greater than zero.',
      );
    }
    if (advanceAmount < 0) {
      throw const BookingValidationException(
        'Advance payment cannot be negative.',
      );
    }
    if (advanceAmount > booking.totalPrice + kMoneyEpsilon) {
      throw const BookingValidationException(
        'Advance payment cannot be more than the total price.',
      );
    }

    final db = await _database.database;
    return db.transaction((txn) async {
      final bookingId = await txn.insert('bookings', booking.toDbMap());
      if (advanceAmount > kMoneyEpsilon) {
        final advance = Payment(
          bookingId: bookingId,
          amount: roundMoney(advanceAmount),
          paidOn: booking.createdAt.dateOnly,
          label: Payment.advanceLabel,
          createdAt: booking.createdAt,
        );
        await txn.insert('payments', advance.toDbMap());
      }
      return bookingId;
    });
  }

  Future<void> updateBooking(Booking booking) async {
    final id = booking.id;
    if (id == null) {
      throw const BookingValidationException(
        'Cannot update a booking without an id.',
      );
    }
    if (booking.totalPrice <= 0) {
      throw const BookingValidationException(
        'Total price must be greater than zero.',
      );
    }

    final db = await _database.database;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'bookings',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isEmpty) throw const BookingNotFoundException();

      final paidRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS paid FROM payments WHERE booking_id = ?',
        [id],
      );
      final paid = (paidRows.first['paid'] as num?)?.toDouble() ?? 0;
      if (booking.totalPrice + kMoneyEpsilon < paid) {
        throw const BookingValidationException(
          'Total price cannot be less than payments already received.',
        );
      }

      final updated = await txn.update(
        'bookings',
        booking.toDbMap(),
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated == 0) throw const BookingNotFoundException();
    });
  }

  Future<void> deleteBooking(int id) async {
    final db = await _database.database;
    final deleted = await db.delete(
      'bookings',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (deleted == 0) throw const BookingNotFoundException();
  }

  /// Records an additional payment after re-checking the balance inside a
  /// transaction, so the ledger can never exceed the booking total.
  Future<int> addPayment({
    required int bookingId,
    required double amount,
    required DateTime paidOn,
    String? note,
    DateTime? createdAt,
  }) async {
    if (amount <= kMoneyEpsilon) {
      throw const PaymentException('Payment amount must be greater than zero.');
    }

    final db = await _database.database;
    return db.transaction((txn) async {
      final bookingRows = await txn.query(
        'bookings',
        columns: ['id', 'total_price'],
        where: 'id = ?',
        whereArgs: [bookingId],
        limit: 1,
      );
      if (bookingRows.isEmpty) throw const BookingNotFoundException();

      final totalPrice = (bookingRows.first['total_price'] as num).toDouble();
      final paidRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS paid FROM payments WHERE booking_id = ?',
        [bookingId],
      );
      final paid = (paidRows.first['paid'] as num?)?.toDouble() ?? 0;
      final remaining = roundMoney(totalPrice - paid);
      if (remaining <= kMoneyEpsilon) {
        throw const PaymentException('This booking is already fully paid.');
      }
      if (amount > remaining + kMoneyEpsilon) {
        throw const PaymentException('Payment exceeds the remaining balance.');
      }

      final now = createdAt ?? DateTime.now();
      final payment = Payment(
        bookingId: bookingId,
        amount: roundMoney(amount),
        paidOn: paidOn.dateOnly,
        label: Payment.paymentLabel,
        note: (note == null || note.trim().isEmpty) ? null : note.trim(),
        createdAt: now,
      );
      return txn.insert('payments', payment.toDbMap());
    });
  }

  /// Replaces the whole ledger in one transaction (used by backup restore).
  Future<void> replaceAll(List<Booking> bookings) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('payments');
      await txn.delete('bookings');
      for (final booking in bookings) {
        final bookingId = booking.id;
        if (bookingId == null) {
          throw const BookingValidationException(
            'Backup bookings must have an id.',
          );
        }
        await txn.insert('bookings', booking.toDbMap(includeId: true));
        for (final payment in booking.payments) {
          await txn.insert(
            'payments',
            payment.copyWith(bookingId: bookingId).toDbMap(includeId: true),
          );
        }
      }
    });
  }

  Future<Map<String, String>> readSettings() async {
    final db = await _database.database;
    final rows = await db.query('settings');
    return {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  Future<void> writeSettings(Map<String, String> values) async {
    if (values.isEmpty) return;
    final db = await _database.database;
    final batch = db.batch();
    values.forEach((key, value) {
      batch.insert('settings', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await batch.commit(noResult: true);
  }
}
