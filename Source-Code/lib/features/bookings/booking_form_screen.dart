import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_x.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_backdrop.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/models/booking.dart';
import '../../data/models/booking_category.dart';
import '../../data/models/payment_status.dart';
import '../../data/repositories/booking_repository.dart';
import '../../state/app_scope.dart';

/// Result returned when a booking was created or updated from the form.
class BookingFormResult {
  const BookingFormResult({required this.wasCreated, required this.bookingId});

  final bool wasCreated;
  final int bookingId;
}

/// Add or edit a booking. Shows a live total / advance / balance preview and
/// validates every field before writing to SQLite.
class BookingFormScreen extends StatefulWidget {
  const BookingFormScreen({super.key, this.booking});

  final Booking? booking;

  bool get isEditing => booking != null;

  @override
  State<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends State<BookingFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _clientController;
  late final TextEditingController _phoneController;
  late final TextEditingController _titleController;
  late final TextEditingController _totalController;
  late final TextEditingController _advanceController;
  late final TextEditingController _notesController;

  late BookingCategory _category;
  DateTime? _eventDate;
  DateTime? _dueDate;
  bool _submitted = false;
  bool _saving = false;

  bool get _isEditing => widget.booking != null;
  double get _existingPaid => widget.booking?.totalPaid ?? 0;

  @override
  void initState() {
    super.initState();
    final booking = widget.booking;
    _clientController = TextEditingController(text: booking?.clientName ?? '');
    _phoneController = TextEditingController(text: booking?.clientPhone ?? '');
    _titleController = TextEditingController(text: booking?.eventTitle ?? '');
    _totalController = TextEditingController(
      text: booking == null
          ? ''
          : AppFormatters.amountInput(booking.totalPrice),
    );
    _advanceController = TextEditingController();
    _notesController = TextEditingController(text: booking?.notes ?? '');
    _category = booking?.category ?? BookingCategory.wedding;
    _eventDate = booking?.eventDate;
    _dueDate = booking?.dueDate;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // New bookings default to today for both dates (injected clock aware).
    final today = AppScope.of(context, listen: false).today;
    _eventDate ??= today;
    _dueDate ??= today;
  }

  @override
  void dispose() {
    _clientController.dispose();
    _phoneController.dispose();
    _titleController.dispose();
    _totalController.dispose();
    _advanceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isEvent}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final controller = AppScope.of(context, listen: false);
    final current = (isEvent ? _eventDate : _dueDate) ?? controller.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: isEvent ? 'Select event date' : 'Select payment deadline',
      builder: (context, child) => Theme(
        data: Theme.of(context),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isEvent) {
        _eventDate = picked.dateOnly;
      } else {
        _dueDate = picked.dateOnly;
      }
    });
  }

  String? _validateTotal(String? raw) {
    final value = AppFormatters.parseAmount(raw);
    if (value == null) return 'Enter the total price.';
    if (!value.isFinite || value <= 0) {
      return 'Total price must be greater than zero.';
    }
    if (_isEditing && roundMoney(value) + kMoneyEpsilon < _existingPaid) {
      return 'Total cannot be less than ${AppFormatters.currency(_existingPaid)} already received.';
    }
    return null;
  }

  String? _validateAdvance(String? raw) {
    if (_isEditing) return null;
    final text = raw?.trim() ?? '';
    if (text.isEmpty) return null;
    final advance = AppFormatters.parseAmount(text);
    if (advance == null) return 'Enter a valid advance amount.';
    if (advance < 0) return 'Advance cannot be negative.';
    final total = AppFormatters.parseAmount(_totalController.text);
    if (total != null && advance > roundMoney(total) + kMoneyEpsilon) {
      return 'Advance cannot be more than the total price.';
    }
    return null;
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final controller = AppScope.of(context, listen: false);
    final total = roundMoney(AppFormatters.parseAmount(_totalController.text)!);
    final advance = _isEditing
        ? 0.0
        : roundMoney(AppFormatters.parseAmount(_advanceController.text) ?? 0);
    final eventDate = (_eventDate ?? controller.today).dateOnly;
    final dueDate = (_dueDate ?? controller.today).dateOnly;

    setState(() => _saving = true);
    try {
      final now = controller.now;
      final existing = widget.booking;
      final draft = Booking(
        id: existing?.id,
        clientName: _clientController.text.trim(),
        clientPhone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        eventTitle: _titleController.text.trim().isEmpty
            ? null
            : _titleController.text.trim(),
        category: _category,
        eventDate: eventDate,
        dueDate: dueDate,
        totalPrice: total,
        notes: _notesController.text.trim(),
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        payments: existing?.payments ?? const [],
      );

      final int id;
      if (_isEditing) {
        await controller.updateBooking(draft);
        id = existing!.id!;
      } else {
        id = await controller.addBooking(
          booking: draft,
          advancePayment: advance,
        );
      }

      if (!mounted) return;
      Navigator.of(context)
          .pop(BookingFormResult(wasCreated: !_isEditing, bookingId: id));
    } on BookingValidationException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(context, error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(
        context,
        _isEditing
            ? "We couldn't update this booking. Please try again."
            : "We couldn't save this booking. Please try again.",
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = AppScope.of(context);
    final today = controller.today;
    final eventDate = _eventDate ?? today;
    final dueDate = _dueDate ?? today;
    final totalValue = AppFormatters.parseAmount(_totalController.text) ?? 0;
    final advanceValue = _isEditing
        ? _existingPaid
        : (AppFormatters.parseAmount(_advanceController.text) ?? 0);
    final total = roundMoney(
      totalValue.isFinite && totalValue > 0 ? totalValue : 0,
    );
    final advance = roundMoney(advanceValue);
    final balance = roundMoney(total - advance > 0 ? total - advance : 0);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('booking_form_back'),
          tooltip: 'Back',
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(_isEditing ? 'Edit booking' : 'New booking'),
      ),
      body: AppBackdrop(
        child: SafeArea(
          top: false,
          child: Form(
            key: _formKey,
            autovalidateMode: _submitted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isEditing ? 'Update the details for this booking.' : 'A few details now, and Notifyloop handles the follow-ups.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // -------------------------------------------------------
                      // Client & event
                      // -------------------------------------------------------
                      _FormSection(
                        title: 'Client & event',
                        subtitle: 'Who is it for and what are you celebrating?',
                        icon: Icons.person_outline_rounded,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextFormField(
                              key: const ValueKey('booking_client_field'),
                              controller: _clientController,
                              textInputAction: TextInputAction.next,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Client name *',
                                hintText: 'e.g. Aarav & Meera',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Client name is required.';
                                }
                                if (value.trim().length > 80) {
                                  return 'Client name is too long.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              key: const ValueKey('booking_phone_field'),
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9+\-() ]'),
                                ),
                                LengthLimitingTextInputFormatter(20),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Phone number (optional)',
                                hintText: 'e.g. +91 98765 43210',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              key: const ValueKey('booking_title_field'),
                              controller: _titleController,
                              textInputAction: TextInputAction.done,
                              textCapitalization: TextCapitalization.words,
                              maxLength: 80,
                              decoration: const InputDecoration(
                                labelText: 'Event name or package (optional)',
                                hintText: 'e.g. Grand Ballroom Wedding',
                                prefixIcon: Icon(Icons.celebration_outlined),
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Category',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final category in BookingCategory.values)
                                  _CategoryOption(
                                    key: ValueKey('category_${category.name}'),
                                    category: category,
                                    selected: _category == category,
                                    onTap: _saving
                                        ? null
                                        : () => setState(
                                            () => _category = category,
                                          ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // -------------------------------------------------------
                      // Dates
                      // -------------------------------------------------------
                      _FormSection(
                        title: 'Dates',
                        subtitle:
                            'When is the event, and by when should it be paid?',
                        icon: Icons.event_rounded,
                        child: Column(
                          children: [
                            _DateField(
                              key: const ValueKey('booking_event_date_field'),
                              label: 'Event date',
                              helper: AppFormatters.relativeDay(
                                eventDate,
                                today,
                              ),
                              value: AppFormatters.fullDate(eventDate),
                              icon: Icons.event_available_rounded,
                              color: AppColors.purple,
                              softColor: AppColors.purpleSoft,
                              onTap: _saving
                                  ? null
                                  : () => _pickDate(isEvent: true),
                            ),
                            const SizedBox(height: 12),
                            _DateField(
                              key: const ValueKey('booking_due_date_field'),
                              label: 'Payment deadline',
                              helper: AppFormatters.deadlineLabel(
                                dueDate,
                                today,
                              ),
                              value: AppFormatters.fullDate(dueDate),
                              icon: Icons.alarm_rounded,
                              color: AppColors.pinkDeep,
                              softColor: AppColors.pinkSoft,
                              onTap: _saving
                                  ? null
                                  : () => _pickDate(isEvent: false),
                            ),
                            if (dueDate.isBeforeDate(today) && total > advance)
                              ..._buildPastDeadlineNote(theme),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // -------------------------------------------------------
                      // Payments
                      // -------------------------------------------------------
                      _FormSection(
                        title: 'Payments',
                        subtitle: _isEditing
                            ? 'Adjust the total price if the package changed.'
                            : 'Set the total price and any advance already received.',
                        icon: Icons.payments_outlined,
                        child: Column(
                          children: [
                            TextFormField(
                              key: const ValueKey('booking_total_field'),
                              controller: _totalController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              textInputAction: TextInputAction.next,
                              inputFormatters: [AmountInputFormatter()],
                              onChanged: (_) {
                                if (_submitted) {
                                  _formKey.currentState?.validate();
                                }
                                setState(() {});
                              },
                              decoration: const InputDecoration(
                                labelText: 'Total price *',
                                hintText: 'e.g. 75000',
                                prefixText: '₹ ',
                                prefixStyle: TextStyle(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                                prefixIcon: Icon(Icons.receipt_long_outlined),
                              ),
                              validator: _validateTotal,
                            ),
                            if (!_isEditing) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                key: const ValueKey('booking_advance_field'),
                                controller: _advanceController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                textInputAction: TextInputAction.next,
                                inputFormatters: [AmountInputFormatter()],
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText:
                                      'Advance payment received (optional)',
                                  hintText: 'e.g. 20000',
                                  prefixText: '₹ ',
                                  prefixStyle: TextStyle(
                                    color: AppColors.ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  prefixIcon: Icon(Icons.savings_outlined),
                                ),
                                validator: _validateAdvance,
                              ),
                            ],
                            const SizedBox(height: 16),
                            _PaymentPreview(
                              total: total,
                              advance: advance,
                              balance: balance,
                              isEditing: _isEditing,
                              dueDate: dueDate,
                              today: today,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // -------------------------------------------------------
                      // Notes
                      // -------------------------------------------------------
                      _FormSection(
                        title: 'Notes',
                        subtitle:
                            'Venue, package inclusions, special requests…',
                        icon: Icons.sticky_note_2_outlined,
                        child: TextFormField(
                          key: const ValueKey('booking_notes_field'),
                          controller: _notesController,
                          maxLines: 4,
                          minLines: 3,
                          maxLength: 500,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'Anything you want to remember about this booking',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      GradientButton(
                        key: const ValueKey('booking_save_button'),
                        label: _isEditing ? 'Save changes' : 'Create booking',
                        icon: _isEditing
                            ? Icons.save_rounded
                            : Icons.check_rounded,
                        isLoading: _saving,
                        onPressed: _saving ? null : _save,
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          _isEditing
                              ? 'Payments already recorded are kept as they are.'
                              : 'You can record more payments from the booking details.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.inkFaint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPastDeadlineNote(ThemeData theme) => [
    const SizedBox(height: 12),
    Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: AppColors.warning,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'This deadline is in the past, so the balance will show as Overdue.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF8A5200),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  ];
}

/// Allows digits with up to two decimal places (no negatives, commas or symbols).
class AmountInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text.replaceAll(',', '');
    if (text.isEmpty) return newValue.copyWith(text: text);
    if (!RegExp(r'^\d{0,9}(\.\d{0,2})?$').hasMatch(text)) return oldValue;
    return newValue.copyWith(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.purpleSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.purple, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.inkMuted,
                        fontSize: 11.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _CategoryOption extends StatelessWidget {
  const _CategoryOption({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final BookingCategory category;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${category.label} category',
      child: Material(
        color: selected ? category.softColor : AppColors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? category.color : AppColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  category.icon,
                  size: 17,
                  color: selected ? category.color : AppColors.inkMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  category.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected ? category.color : AppColors.navy,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.value,
    required this.helper,
    required this.icon,
    required this.color,
    required this.softColor,
    required this.onTap,
  });

  final String label;
  final String value;
  final String helper;
  final IconData icon;
  final Color color;
  final Color softColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: softColor,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Icon(
                    Icons.edit_calendar_rounded,
                    color: AppColors.inkFaint,
                    size: 20,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    helper,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentPreview extends StatelessWidget {
  const _PaymentPreview({
    required this.total,
    required this.advance,
    required this.balance,
    required this.isEditing,
    required this.dueDate,
    required this.today,
  });

  final double total;
  final double advance;
  final double balance;
  final bool isEditing;
  final DateTime dueDate;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paid = advance.clamp(0.0, total <= 0 ? 0.0 : total).toDouble();
    final fraction = total <= 0 ? 0.0 : (paid / total).clamp(0.0, 1.0);

    final PaymentStatus status;
    if (total <= 0) {
      status = PaymentStatus.unpaid;
    } else if (balance <= kMoneyEpsilon) {
      status = PaymentStatus.paid;
    } else if (dueDate.isBeforeDate(today)) {
      status = PaymentStatus.overdue;
    } else if (paid > kMoneyEpsilon) {
      status = PaymentStatus.partiallyPaid;
    } else {
      status = PaymentStatus.unpaid;
    }

    return Container(
      key: const ValueKey('booking_payment_preview'),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF1EEFF), Color(0xFFFFF1F8)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isEditing ? 'Updated payment summary' : 'Payment summary',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              StatusBadge(status: status, compact: true),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _PreviewCell(
                label: 'Total',
                value: total > 0 ? AppFormatters.currency(total) : '—',
              ),
              _PreviewCell(
                label: isEditing ? 'Received' : 'Advance',
                value: advance > 0 ? AppFormatters.currency(advance) : '₹0',
              ),
              _PreviewCell(
                label: 'Balance',
                value: total > 0 ? AppFormatters.currency(balance) : '—',
                highlight: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.8),
              valueColor: AlwaysStoppedAnimation<Color>(
                status == PaymentStatus.paid
                    ? AppColors.success
                    : status == PaymentStatus.overdue
                    ? AppColors.danger
                    : AppColors.purple,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isEditing
                ? 'Only the total price can change here; existing payments stay attached to this booking.'
                : 'The balance is calculated automatically from the advance you enter.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.inkMuted,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewCell extends StatelessWidget {
  const _PreviewCell({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.inkMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
                color: highlight ? AppColors.purple : AppColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
