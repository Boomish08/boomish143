import 'package:material_ui/material_ui.dart';

/// Payment health of a booking, derived from its payments and deadline.
enum PaymentStatus { paid, partiallyPaid, unpaid, overdue }

extension PaymentStatusX on PaymentStatus {
  String get label => switch (this) {
    PaymentStatus.paid => 'Paid',
    PaymentStatus.partiallyPaid => 'Partially Paid',
    PaymentStatus.unpaid => 'Unpaid',
    PaymentStatus.overdue => 'Overdue',
  };

  IconData get icon => switch (this) {
    PaymentStatus.paid => Icons.check_circle_rounded,
    PaymentStatus.partiallyPaid => Icons.timelapse_rounded,
    PaymentStatus.unpaid => Icons.schedule_rounded,
    PaymentStatus.overdue => Icons.error_rounded,
  };

  Color get color => switch (this) {
    PaymentStatus.paid => const Color(0xFF0E9F6E),
    PaymentStatus.partiallyPaid => const Color(0xFFD97706),
    PaymentStatus.unpaid => const Color(0xFF5B6784),
    PaymentStatus.overdue => const Color(0xFFE5484D),
  };

  Color get softColor => switch (this) {
    PaymentStatus.paid => const Color(0xFFE5F8F0),
    PaymentStatus.partiallyPaid => const Color(0xFFFFF3DF),
    PaymentStatus.unpaid => const Color(0xFFEEF1F7),
    PaymentStatus.overdue => const Color(0xFFFFECEC),
  };
}
