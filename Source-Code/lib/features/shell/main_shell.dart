import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/navigation/app_page_route.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_backdrop.dart';
import '../../core/widgets/feedback.dart';
import '../bookings/booking_details_screen.dart';
import '../bookings/booking_form_screen.dart';
import '../bookings/bookings_screen.dart';
import '../calendar/calendar_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../settings/settings_screen.dart';

/// Hosts the four primary tabs (Home, Bookings, Calendar, Settings) with a
/// floating pill-style bottom navigation bar and the shared "New booking" FAB.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  void _selectTab(int index) {
    if (index == _index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _index = index);
  }

  Future<void> _openNewBooking() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await Navigator.of(context)
        .push<BookingFormResult>(appPageRoute(const BookingFormScreen()));
    if (!mounted || result == null) return;
    if (result.wasCreated) {
      showAppSnackBar(context, 'Booking created successfully.');
    }
  }

  void _openBooking(int bookingId) {
    Navigator.of(context)
        .push(appPageRoute(BookingDetailsScreen(bookingId: bookingId)));
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showFab = (_index == 0 || _index == 1) && !keyboardOpen;

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _index != 0) _selectTab(0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: AppColors.background,
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarDividerColor: Colors.transparent,
        ),
        child: Scaffold(
          extendBody: true,
          backgroundColor: AppColors.background,
          body: AppBackdrop(
            child: IndexedStack(
              index: _index,
              children: [
                DashboardScreen(
                  onOpenTab: _selectTab,
                  onAddBooking: _openNewBooking,
                  onOpenBooking: _openBooking,
                ),
                BookingsScreen(
                  onAddBooking: _openNewBooking,
                  onOpenBooking: _openBooking,
                ),
                CalendarScreen(onOpenBooking: _openBooking),
                const SettingsScreen(),
              ],
            ),
          ),
          floatingActionButton: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutBack,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(scale: animation, child: child),
              );
            },
            child: showFab
                ? FloatingActionButton.extended(
                    key: ValueKey('new_booking_fab_$_index'),
                    heroTag: 'new_booking_fab',
                    onPressed: _openNewBooking,
                    backgroundColor: AppColors.purple,
                    foregroundColor: Colors.white,
                    elevation: 5,
                    highlightElevation: 7,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 22),
                    label: const Text(
                      'New booking',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        letterSpacing: -0.1,
                      ),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('fab_hidden')),
          ),
          bottomNavigationBar: _FloatingNavBar(
            index: _index,
            onSelected: _selectTab,
          ),
        ),
      ),
    );
  }
}

class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({required this.index, required this.onSelected});

  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.12),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
            BoxShadow(
              color: AppColors.purple.withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: onSelected,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.space_dashboard_outlined),
                selectedIcon: Icon(Icons.space_dashboard_rounded),
                label: 'Home',
                tooltip: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.event_note_outlined),
                selectedIcon: Icon(Icons.event_note_rounded),
                label: 'Bookings',
                tooltip: 'Bookings',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'Calendar',
                tooltip: 'Calendar',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
                tooltip: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
