/// User-controlled reminder preferences, persisted in the settings table.
class ReminderPreferences {
  const ReminderPreferences({
    this.enabled = true,
    this.eventReminders = true,
    this.paymentReminders = true,
    this.eventLeadDays = 1,
    this.paymentLeadDays = 3,
    this.reminderHour = 9,
  });

  static const ReminderPreferences defaults = ReminderPreferences();
  static const List<int> leadOptions = [1, 2, 3, 7];
  static const List<int> hourOptions = [8, 9, 10, 18];

  final bool enabled;
  final bool eventReminders;
  final bool paymentReminders;
  final int eventLeadDays;
  final int paymentLeadDays;

  /// 24-hour local hour at which reminders are delivered.
  final int reminderHour;

  String get leadSummary {
    if (!enabled) return 'Reminders are paused';
    final parts = <String>[];
    if (eventReminders) {
      parts.add('Events ${_daysLabel(eventLeadDays)}');
    }
    if (paymentReminders) {
      parts.add('Payments ${_daysLabel(paymentLeadDays)}');
    }
    if (parts.isEmpty) return 'No reminder types selected';
    return '${parts.join(' • ')} at ${hourLabel(reminderHour)}';
  }

  static String _daysLabel(int days) =>
      days == 1 ? '1 day before' : '$days days before';

  static String leadLabel(int days) => _daysLabel(days);

  static String hourLabel(int hour) {
    final suffix = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$h12:00 $suffix';
  }

  ReminderPreferences copyWith({
    bool? enabled,
    bool? eventReminders,
    bool? paymentReminders,
    int? eventLeadDays,
    int? paymentLeadDays,
    int? reminderHour,
  }) {
    return ReminderPreferences(
      enabled: enabled ?? this.enabled,
      eventReminders: eventReminders ?? this.eventReminders,
      paymentReminders: paymentReminders ?? this.paymentReminders,
      eventLeadDays: eventLeadDays ?? this.eventLeadDays,
      paymentLeadDays: paymentLeadDays ?? this.paymentLeadDays,
      reminderHour: reminderHour ?? this.reminderHour,
    );
  }

  Map<String, String> toSettingsMap() => {
    'reminders_enabled': enabled ? '1' : '0',
    'event_reminders_enabled': eventReminders ? '1' : '0',
    'payment_reminders_enabled': paymentReminders ? '1' : '0',
    'event_lead_days': '$eventLeadDays',
    'payment_lead_days': '$paymentLeadDays',
    'reminder_hour': '$reminderHour',
  };

  factory ReminderPreferences.fromSettings(Map<String, String> settings) {
    bool readBool(String key, bool fallback) {
      final value = settings[key];
      if (value == null) return fallback;
      return value == '1' || value.toLowerCase() == 'true';
    }

    int readChoice(String key, List<int> options, int fallback) {
      final value = int.tryParse(settings[key] ?? '');
      return value != null && options.contains(value) ? value : fallback;
    }

    return ReminderPreferences(
      enabled: readBool('reminders_enabled', true),
      eventReminders: readBool('event_reminders_enabled', true),
      paymentReminders: readBool('payment_reminders_enabled', true),
      eventLeadDays: readChoice('event_lead_days', leadOptions, 1),
      paymentLeadDays: readChoice('payment_lead_days', leadOptions, 3),
      reminderHour: readChoice('reminder_hour', hourOptions, 9),
    );
  }
}
