import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/utils/formatters.dart';
import '../data/models/booking.dart';
import '../data/models/booking_category.dart';
import '../data/models/payment_status.dart';
import 'file_share.dart';

/// RFC 4180-style CSV export of bookings and their payment history.
class CsvCodec {
  CsvCodec._();

  static const List<String> headers = [
    'Booking ID',
    'Client Name',
    'Phone',
    'Event Title',
    'Category',
    'Event Date',
    'Payment Deadline',
    'Total Price',
    'Advance Payment',
    'Total Paid',
    'Remaining Balance',
    'Payment Status',
    'Notes',
    'Payments',
  ];

  static String encode(List<Booking> bookings, {required DateTime today}) {
    final sorted = [...bookings]
      ..sort((a, b) {
        final byDate = a.eventDate.compareTo(b.eventDate);
        return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
      });

    final buffer = StringBuffer('\uFEFF');
    buffer.writeln(headers.map(escape).join(','));

    for (final booking in sorted) {
      final payments = [...booking.payments]
        ..sort((a, b) => a.paidOn.compareTo(b.paidOn));
      final paymentLog = payments
          .map((payment) {
            final parts = [
              AppFormatters.isoDate(payment.paidOn),
              payment.label,
              AppFormatters.amountPlain(payment.amount),
              if ((payment.note ?? '').trim().isNotEmpty) payment.note!.trim(),
            ];
            return parts.join(' | ');
          })
          .join(' ; ');

      final row = <Object?>[
        booking.id,
        booking.clientName,
        booking.clientPhone ?? '',
        booking.eventTitle ?? '',
        booking.category.label,
        AppFormatters.isoDate(booking.eventDate),
        AppFormatters.isoDate(booking.dueDate),
        AppFormatters.amountPlain(booking.totalPrice),
        AppFormatters.amountPlain(booking.advancePaid),
        AppFormatters.amountPlain(booking.totalPaid),
        AppFormatters.amountPlain(booking.remainingBalance),
        booking.statusOn(today).label,
        booking.notes,
        paymentLog,
      ];
      buffer.writeln(row.map(escape).join(','));
    }

    return buffer.toString();
  }

  static String escape(Object? value) {
    final text = value?.toString() ?? '';
    final needsQuotes =
        text.contains(',') ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r');
    if (!needsQuotes) return text;
    return '"${text.replaceAll('"', '""')}"';
  }
}

class CsvService {
  CsvService({
    Future<Directory> Function()? directoryProvider,
    FileShareCallback? shareFile,
  }) : _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory,
       _shareFile = shareFile ?? shareGeneratedFile;

  final Future<Directory> Function() _directoryProvider;
  final FileShareCallback _shareFile;

  Future<Directory> _exportDirectory() async {
    final root = await _directoryProvider();
    final directory = Directory(p.join(root.path, 'Notifyloop', 'exports'));
    directory.createSync(recursive: true);
    return directory;
  }

  Future<GeneratedFile> exportCsv(
    List<Booking> bookings, {
    required DateTime now,
  }) async {
    final directory = await _exportDirectory();
    final fileName = 'notifyloop-bookings-${AppFormatters.fileStamp(now)}.csv';
    final file = File(p.join(directory.path, fileName));
    final contents = CsvCodec.encode(bookings, today: now);
    // Exports are small text files; a synchronous write keeps the flow
    // deterministic and complete before the sheet is shown.
    file.writeAsStringSync(contents, encoding: utf8, flush: true);
    return GeneratedFile(
      path: file.path,
      fileName: fileName,
      createdAt: now,
      sizeBytes: file.lengthSync(),
    );
  }

  Future<void> shareCsv(GeneratedFile file) {
    return _shareFile(
      path: file.path,
      subject: 'Notifyloop bookings export',
      text: 'Notifyloop bookings • ${file.fileName}',
      mimeType: 'text/csv',
    );
  }
}
