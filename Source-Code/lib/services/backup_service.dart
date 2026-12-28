import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/utils/formatters.dart';
import '../data/models/booking.dart';
import '../data/models/booking_category.dart';
import '../data/models/payment.dart';
import 'file_share.dart';

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BackupPayload {
  const BackupPayload({
    required this.schemaVersion,
    required this.exportedAt,
    required this.bookings,
  });

  final int schemaVersion;
  final DateTime exportedAt;
  final List<Booking> bookings;

  int get bookingCount => bookings.length;
  int get paymentCount =>
      bookings.fold(0, (total, booking) => total + booking.payments.length);
}

/// Encodes and validates the versioned JSON backup format.
class BackupCodec {
  BackupCodec._();

  static const String appName = 'Notifyloop';
  static const int currentSchemaVersion = 1;

  static String encode(List<Booking> bookings, {required DateTime exportedAt}) {
    final payload = <String, Object?>{
      'app': appName,
      'schemaVersion': currentSchemaVersion,
      'exportedAt': exportedAt.toIso8601String(),
      'bookings': bookings.map((booking) => booking.toBackupJson()).toList(),
    };
    return '${const JsonEncoder.withIndent('  ').convert(payload)}\n';
  }

  static BackupPayload decode(String source) {
    final Object? raw;
    try {
      raw = jsonDecode(source);
    } on FormatException {
      throw const BackupFormatException('This file is not valid JSON.');
    }

    if (raw is! Map) {
      throw const BackupFormatException(
        'This backup file is not in the expected format.',
      );
    }
    final root = Map<String, dynamic>.from(raw);

    if (root['app'] != appName) {
      throw const BackupFormatException(
        'This file was not created by Notifyloop.',
      );
    }
    final version = root['schemaVersion'];
    if (version is! int || version != currentSchemaVersion) {
      throw const BackupFormatException(
        'This backup version is not supported. Please use a Notifyloop v1 backup.',
      );
    }

    final exportedAt = _parseTimestamp(root['exportedAt'], 'export date');
    final rawBookings = root['bookings'];
    if (rawBookings is! List) {
      throw const BackupFormatException(
        'The backup is missing its bookings list.',
      );
    }

    final bookingIds = <int>{};
    final paymentIds = <int>{};
    final bookings = <Booking>[];

    for (var i = 0; i < rawBookings.length; i++) {
      final label = 'booking ${i + 1}';
      final map = _asMap(rawBookings[i], label);

      final id = _positiveInt(map['id'], '$label id');
      if (!bookingIds.add(id)) {
        throw BackupFormatException(
          'The backup contains duplicate booking id $id.',
        );
      }

      final clientName = _nonEmptyString(
        map['clientName'],
        '$label client name',
      );
      final phone = _optionalString(map['clientPhone'], '$label phone');
      final title = _optionalString(map['eventTitle'], '$label event title');
      final category = _category(map['category'], label);
      final eventDate = _dateOnly(map['eventDate'], '$label event date');
      final dueDate = _dateOnly(map['dueDate'], '$label payment deadline');
      final totalPrice = _positiveNumber(
        map['totalPrice'],
        '$label total price',
      );
      final notes = _optionalString(map['notes'], '$label notes') ?? '';
      final createdAt = _parseTimestamp(
        map['createdAt'],
        '$label creation date',
      );
      final updatedAt = _parseTimestamp(map['updatedAt'], '$label update date');

      final rawPayments = map['payments'];
      if (rawPayments is! List) {
        throw BackupFormatException(
          'The backup is missing payments for $label.',
        );
      }

      final payments = <Payment>[];
      for (var j = 0; j < rawPayments.length; j++) {
        final paymentLabel = '$label payment ${j + 1}';
        final paymentMap = _asMap(rawPayments[j], paymentLabel);
        final paymentId = _positiveInt(paymentMap['id'], '$paymentLabel id');
        if (!paymentIds.add(paymentId)) {
          throw BackupFormatException(
            'The backup contains duplicate payment id $paymentId.',
          );
        }
        final parentId = _positiveInt(
          paymentMap['bookingId'],
          '$paymentLabel bookingId',
        );
        if (parentId != id) {
          throw BackupFormatException(
            '$paymentLabel refers to a different booking than the one it is stored in.',
          );
        }
        payments.add(
          Payment(
            id: paymentId,
            bookingId: id,
            amount: _positiveNumber(
              paymentMap['amount'],
              '$paymentLabel amount',
            ),
            paidOn: _dateOnly(paymentMap['paidOn'], '$paymentLabel date'),
            label: _nonEmptyString(paymentMap['label'], '$paymentLabel label'),
            note: _optionalString(paymentMap['note'], '$paymentLabel note'),
            createdAt: _parseTimestamp(
              paymentMap['createdAt'],
              '$paymentLabel creation date',
            ),
          ),
        );
      }

      final paid = roundMoney(
        payments.fold<double>(0, (sum, payment) => sum + payment.amount),
      );
      if (paid > totalPrice + kMoneyEpsilon) {
        throw BackupFormatException(
          'Payments for $label exceed its total price, so the backup is inconsistent.',
        );
      }

      bookings.add(
        Booking(
          id: id,
          clientName: clientName,
          clientPhone: _blankToNull(phone),
          eventTitle: _blankToNull(title),
          category: category,
          eventDate: eventDate,
          dueDate: dueDate,
          totalPrice: roundMoney(totalPrice),
          notes: notes,
          createdAt: createdAt,
          updatedAt: updatedAt,
          payments: List.unmodifiable(payments),
        ),
      );
    }

    return BackupPayload(
      schemaVersion: version,
      exportedAt: exportedAt,
      bookings: bookings,
    );
  }

  static Map<String, dynamic> _asMap(Object? value, String label) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw BackupFormatException('The backup has an invalid entry for $label.');
  }

  static int _positiveInt(Object? value, String label) {
    if (value is int && value > 0) return value;
    throw BackupFormatException('Invalid $label in the backup.');
  }

  static double _positiveNumber(Object? value, String label) {
    if (value is num && value.isFinite && value > 0) return value.toDouble();
    throw BackupFormatException('Invalid $label in the backup.');
  }

  static String _nonEmptyString(Object? value, String label) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw BackupFormatException('Invalid $label in the backup.');
  }

  static String? _optionalString(Object? value, String label) {
    if (value == null) return null;
    if (value is String) return value;
    throw BackupFormatException('Invalid $label in the backup.');
  }

  static String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static BookingCategory _category(Object? value, String label) {
    final name = _nonEmptyString(value, '$label category');
    for (final category in BookingCategory.values) {
      if (category.name == name) return category;
    }
    throw BackupFormatException('$label has an unknown booking category.');
  }

  static DateTime _parseTimestamp(Object? value, String label) {
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw BackupFormatException('Invalid $label in the backup.');
  }

  static DateTime _dateOnly(Object? value, String label) {
    if (value is! String) {
      throw BackupFormatException('Invalid $label in the backup.');
    }
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) {
      throw BackupFormatException('Invalid $label in the backup.');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      throw BackupFormatException('Invalid $label in the backup.');
    }
    return date;
  }
}

/// Writes local backups, shares them and picks backup files to restore.
class BackupService {
  BackupService({
    Future<Directory> Function()? directoryProvider,
    FileShareCallback? shareFile,
  }) : _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory,
       _shareFile = shareFile ?? shareGeneratedFile;

  final Future<Directory> Function() _directoryProvider;
  final FileShareCallback _shareFile;

  Future<Directory> _backupDirectory() async {
    final root = await _directoryProvider();
    final directory = Directory(p.join(root.path, 'Notifyloop', 'backups'));
    directory.createSync(recursive: true);
    return directory;
  }

  Future<GeneratedFile> createBackup(
    List<Booking> bookings, {
    required DateTime now,
  }) async {
    final directory = await _backupDirectory();
    final fileName = 'notifyloop-backup-${AppFormatters.fileStamp(now)}.json';
    final file = File(p.join(directory.path, fileName));
    final contents = BackupCodec.encode(bookings, exportedAt: now);
    // Backups are small text files; a synchronous write keeps the flow
    // deterministic and complete before the sheet is shown.
    file.writeAsStringSync(contents, flush: true);
    return GeneratedFile(
      path: file.path,
      fileName: fileName,
      createdAt: now,
      sizeBytes: file.lengthSync(),
    );
  }

  Future<void> shareBackup(GeneratedFile file) {
    return _shareFile(
      path: file.path,
      subject: 'Notifyloop backup',
      text: 'Notifyloop backup • ${file.fileName}',
      mimeType: 'application/json',
    );
  }

  /// Opens the system file picker. Returns null when the user cancels.
  Future<BackupPayload?> pickBackup() async {
    final PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        dialogTitle: 'Choose a Notifyloop backup',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
    } catch (_) {
      throw const BackupFormatException(
        'Could not open the file picker on this device.',
      );
    }
    if (picked == null) return null;

    final String contents;
    try {
      contents = utf8.decode(await picked.readAsBytes());
    } catch (_) {
      throw const BackupFormatException(
        'That file could not be read as a Notifyloop backup.',
      );
    }
    return BackupCodec.decode(contents);
  }
}
