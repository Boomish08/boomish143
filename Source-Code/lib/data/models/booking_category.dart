import 'package:material_ui/material_ui.dart';

/// The five booking categories offered by Notifyloop.
enum BookingCategory { wedding, birthday, corporate, party, other }

extension BookingCategoryX on BookingCategory {
  String get label => switch (this) {
    BookingCategory.wedding => 'Wedding',
    BookingCategory.birthday => 'Birthday',
    BookingCategory.corporate => 'Corporate',
    BookingCategory.party => 'Party',
    BookingCategory.other => 'Other Services',
  };

  String get shortLabel => switch (this) {
    BookingCategory.wedding => 'Wedding',
    BookingCategory.birthday => 'Birthday',
    BookingCategory.corporate => 'Corporate',
    BookingCategory.party => 'Party',
    BookingCategory.other => 'Other',
  };

  String get tagline => switch (this) {
    BookingCategory.wedding => 'Big day, every detail covered',
    BookingCategory.birthday => 'Celebrations and milestone parties',
    BookingCategory.corporate => 'Conferences, launches and offsites',
    BookingCategory.party => 'Private parties and get-togethers',
    BookingCategory.other => 'Custom services and special requests',
  };

  IconData get icon => switch (this) {
    BookingCategory.wedding => Icons.favorite_rounded,
    BookingCategory.birthday => Icons.cake_rounded,
    BookingCategory.corporate => Icons.business_center_rounded,
    BookingCategory.party => Icons.celebration_rounded,
    BookingCategory.other => Icons.design_services_rounded,
  };

  Color get color => switch (this) {
    BookingCategory.wedding => const Color(0xFFE0448F),
    BookingCategory.birthday => const Color(0xFF7C5CFF),
    BookingCategory.corporate => const Color(0xFF2563EB),
    BookingCategory.party => const Color(0xFFF26B7A),
    BookingCategory.other => const Color(0xFF3E5C8A),
  };

  Color get softColor => switch (this) {
    BookingCategory.wedding => const Color(0xFFFDEBF4),
    BookingCategory.birthday => const Color(0xFFEFEAFF),
    BookingCategory.corporate => const Color(0xFFE8F0FF),
    BookingCategory.party => const Color(0xFFFEECEE),
    BookingCategory.other => const Color(0xFFEAF0F8),
  };

  static BookingCategory fromName(String value) {
    return BookingCategory.values.firstWhere(
      (category) => category.name == value,
      orElse: () => BookingCategory.other,
    );
  }
}
