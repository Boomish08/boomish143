import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_backdrop.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/gradient_button.dart';
import '../../state/app_scope.dart';
import '../shell/main_shell.dart';

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.eyebrow,
    required this.icon,
    required this.title,
    required this.description,
    required this.stage,
  });

  final String eyebrow;
  final IconData icon;
  final String title;
  final String description;
  final Widget stage;
}

const List<_OnboardingSlide> _slides = [
  _OnboardingSlide(
    eyebrow: 'BOOKINGS, ORGANISED',
    icon: Icons.event_available_rounded,
    title: 'Every booking, beautifully in one place.',
    description:
        'Add weddings, birthdays, corporate events and more. Keep client details, '
        'event dates and notes neatly organised — and edit them anytime.',
    stage: _BookingStage(),
  ),
  _OnboardingSlide(
    eyebrow: 'PAYMENTS, TRACKED',
    icon: Icons.payments_rounded,
    title: "Know what's paid and what's due.",
    description:
        'Record advances and additional payments in seconds. Notifyloop calculates '
        'every remaining balance and flags overdue deadlines automatically.',
    stage: _PaymentStage(),
  ),
  _OnboardingSlide(
    eyebrow: 'REMINDERS, ON TIME',
    icon: Icons.notifications_active_rounded,
    title: 'Never miss a celebration or a due date.',
    description:
        'Get local notifications before events and payment deadlines, so you can '
        'focus on delivering an unforgettable experience for every client.',
    stage: _ReminderStage(),
  ),
];

/// Three-step introduction shown once on first launch (and replayable from Settings).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _index = 0;
  bool _finishing = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_index >= _slides.length - 1) {
      await _finish();
      return;
    }
    await _pageController.nextPage(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _previous() async {
    if (_index == 0) return;
    await _pageController.previousPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final controller = AppScope.of(context, listen: false);
    try {
      await controller.completeOnboarding();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 520),
          pageBuilder: (context, animation, secondaryAnimation) =>
              const MainShell(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.985, end: 1.0).animate(curved),
                child: child,
              ),
            );
          },
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _finishing = false);
      showAppSnackBar(
        context,
        "We couldn't save your progress. Please try again.",
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLast = _index == _slides.length - 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.background,
      ),
      child: Scaffold(
        body: AppBackdrop(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 10, 14, 4),
                  child: Row(
                    children: [
                      const AppLogo(size: 36, showShadow: false),
                      const SizedBox(width: 10),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Notify',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                letterSpacing: -0.3,
                              ),
                            ),
                            TextSpan(
                              text: 'loop',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                letterSpacing: -0.3,
                                color: AppColors.purple,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        key: const ValueKey('onboarding_skip'),
                        onPressed: _finishing ? null : _finish,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.inkMuted,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        child: Text(
                          'Skip',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: AppColors.inkMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    key: const ValueKey('onboarding_pages'),
                    controller: _pageController,
                    itemCount: _slides.length,
                    onPageChanged: (value) => setState(() => _index = value),
                    itemBuilder: (context, index) {
                      return _SlideView(
                        slide: _slides[index],
                        onSwipeHint:
                            index == _index && index < _slides.length - 1,
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 18),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(_slides.length, (i) {
                          final active = i == _index;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: active ? 30 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.purple
                                  : AppColors.borderStrong,
                              borderRadius: BorderRadius.circular(100),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          if (_index > 0) ...[
                            SizedBox(
                              width: 56,
                              height: 56,
                              child: OutlinedButton(
                                key: const ValueKey('onboarding_back'),
                                onPressed: _finishing ? null : _previous,
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 22,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: GradientButton(
                              key: const ValueKey('onboarding_primary'),
                              label: isLast ? 'Get Started' : 'Next',
                              icon: isLast
                                  ? Icons.rocket_launch_rounded
                                  : Icons.arrow_forward_rounded,
                              isLoading: _finishing,
                              onPressed: _finishing ? null : _next,
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide, required this.onSwipeHint});

  final _OnboardingSlide slide;
  final bool onSwipeHint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 860;
        if (wide) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1020),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 36,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: Center(child: _StageFrame(stage: slide.stage)),
                    ),
                    const SizedBox(width: 44),
                    Expanded(flex: 5, child: _SlideCopy(slide: slide)),
                  ],
                ),
              ),
            ),
          );
        }

        return Column(
          children: [
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _StageFrame(stage: slide.stage),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 2, 28, 2),
              child: _SlideCopy(slide: slide),
            ),
          ],
        );
      },
    );
  }
}

class _StageFrame extends StatelessWidget {
  const _StageFrame({required this.stage});

  final Widget stage;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 330.0;
        final size = math.min(math.min(constraints.maxWidth, maxHeight), 336.0);
        return SizedBox(
          width: size,
          height: size,
          child: FittedBox(fit: BoxFit.contain, child: stage),
        );
      },
    );
  }
}

class _SlideCopy extends StatelessWidget {
  const _SlideCopy({required this.slide});

  final _OnboardingSlide slide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.04),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(slide.icon, size: 14, color: AppColors.purple),
              const SizedBox(width: 6),
              Text(
                slide.eyebrow,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.purple,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          slide.title,
          style: theme.textTheme.headlineLarge?.copyWith(
            fontSize: 28,
            height: 1.18,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          slide.description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.inkMuted,
            height: 1.55,
            fontSize: 14.5,
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Illustration stages (designed on a 320 x 320 canvas and scaled responsively)
// -----------------------------------------------------------------------------

class _StageCanvas extends StatelessWidget {
  const _StageCanvas({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 320,
      height: 320,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(48),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFEDE8FF),
                    Color(0xFFFBE7F3),
                    Color(0xFFFFFFFF),
                  ],
                  stops: [0.0, 0.62, 1.0],
                ),
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.purple.withValues(alpha: 0.14),
                    blurRadius: 44,
                    offset: const Offset(0, 20),
                  ),
                ],
              ),
            ),
          ),
          // Decorative shapes inside the stage bounds.
          Positioned(
            top: -26,
            right: -22,
            child: Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.purple.withValues(alpha: 0.10),
              ),
            ),
          ),
          Positioned(
            bottom: -24,
            left: -20,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.pink.withValues(alpha: 0.14),
              ),
            ),
          ),
          Positioned(
            bottom: 62,
            right: 26,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _BookingStage extends StatelessWidget {
  const _BookingStage();

  @override
  Widget build(BuildContext context) {
    return _StageCanvas(
      children: [
        Positioned(
          top: 42,
          left: 28,
          child: Transform.rotate(
            angle: -0.055,
            child: const _MiniBookingCard(
              width: 224,
              icon: Icons.favorite_rounded,
              iconColor: Color(0xFFE0448F),
              iconBackground: Color(0xFFFDEBF4),
              client: 'Aarav & Meera',
              subtitle: 'Wedding • 12 Dec',
              paidLabel: '₹1,25,000 of ₹1,75,000',
              badgeText: 'Partially Paid',
              badgeColor: Color(0xFFD97706),
              badgeBackground: Color(0xFFFFF3DF),
              progress: 0.71,
              barColor: Color(0xFF6247F5),
            ),
          ),
        ),
        Positioned(
          top: 174,
          right: 22,
          child: Transform.rotate(
            angle: 0.06,
            child: const _MiniBookingCard(
              width: 216,
              icon: Icons.cake_rounded,
              iconColor: Color(0xFF7C5CFF),
              iconBackground: Color(0xFFEFEAFF),
              client: "Riya's 25th",
              subtitle: 'Birthday • 24 Jan',
              paidLabel: '₹32,000 of ₹32,000',
              badgeText: 'Paid',
              badgeColor: Color(0xFF0E9F6E),
              badgeBackground: Color(0xFFE5F8F0),
              progress: 1.0,
              barColor: Color(0xFF0E9F6E),
            ),
          ),
        ),
        const Positioned(
          top: 16,
          right: 16,
          child: _GradientBadge(
            size: 62,
            icon: Icons.event_available_rounded,
            colors: [Color(0xFF6247F5), Color(0xFFF472B6)],
          ),
        ),
        Positioned(
          bottom: 24,
          left: 22,
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.12),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(
              Icons.notifications_active_rounded,
              color: AppColors.pinkDeep,
              size: 25,
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniBookingCard extends StatelessWidget {
  const _MiniBookingCard({
    required this.width,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.client,
    required this.subtitle,
    required this.paidLabel,
    required this.badgeText,
    required this.badgeColor,
    required this.badgeBackground,
    required this.progress,
    required this.barColor,
  });

  final double width;
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String client;
  final String subtitle;
  final String paidLabel;
  final String badgeText;
  final Color badgeColor;
  final Color badgeBackground;
  final double progress;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.10),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      client,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: const Color(0xFFF0F2F9),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  paidLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 9.8,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkMuted,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBackground,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 9.2,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentStage extends StatelessWidget {
  const _PaymentStage();

  @override
  Widget build(BuildContext context) {
    return _StageCanvas(
      children: [
        Positioned(
          top: 46,
          left: 30,
          child: Container(
            width: 242,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.11),
                  blurRadius: 30,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEEAFE),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 17,
                        color: AppColors.purple,
                      ),
                    ),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Text(
                        'Total received',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  '₹1,12,000',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.8,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: const LinearProgressIndicator(
                    value: 0.72,
                    minHeight: 8,
                    backgroundColor: Color(0xFFF0F2F9),
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.purple),
                  ),
                ),
                const SizedBox(height: 10),
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        '72% collected',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.purple,
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Balance ₹43,000',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 165,
          right: 24,
          child: Transform.rotate(
            angle: 0.035,
            child: Container(
              width: 216,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: AppColors.border.withValues(alpha: 0.7),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.12),
                    blurRadius: 26,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5F8F0),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: Color(0xFF0E9F6E),
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Payment received',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          '+ ₹25,000  •  UPI',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDEBF4),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: const Text(
                      'Today',
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.pinkDeep,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Positioned(
          top: 18,
          right: 26,
          child: _GradientBadge(
            size: 64,
            icon: Icons.currency_rupee_rounded,
            colors: [Color(0xFF0B1B3F), Color(0xFF6247F5)],
          ),
        ),
        Positioned(
          bottom: 26,
          left: 24,
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFE0448F), Color(0xFFF472B6)],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.pink.withValues(alpha: 0.35),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReminderStage extends StatelessWidget {
  const _ReminderStage();

  @override
  Widget build(BuildContext context) {
    return _StageCanvas(
      children: [
        Positioned(
          top: 24,
          left: 108,
          child: Container(
            width: 108,
            height: 108,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.9),
                width: 2,
              ),
              color: Colors.white.withValues(alpha: 0.34),
            ),
          ),
        ),
        const Positioned(
          top: 38,
          left: 118,
          child: _GradientBadge(
            size: 88,
            icon: Icons.notifications_active_rounded,
            colors: [Color(0xFF6247F5), Color(0xFF9A5CF6), Color(0xFFF472B6)],
            iconSize: 40,
          ),
        ),
        Positioned(
          top: 122,
          left: 26,
          child: Transform.rotate(
            angle: -0.025,
            child: const _ReminderCard(
              width: 250,
              icon: Icons.event_rounded,
              iconColor: Color(0xFF6247F5),
              iconBackground: Color(0xFFEEEAFE),
              title: 'Payment due tomorrow',
              subtitle: "Kavya's Wedding  •  ₹18,000 left",
              time: '9:00 AM',
            ),
          ),
        ),
        Positioned(
          top: 208,
          right: 22,
          child: Transform.rotate(
            angle: 0.035,
            child: const _ReminderCard(
              width: 244,
              icon: Icons.favorite_rounded,
              iconColor: Color(0xFFE0448F),
              iconBackground: Color(0xFFFDEBF4),
              title: 'Event in 3 days',
              subtitle: 'Rohan & Ishita  •  Grand Palace',
              time: '9:00 AM',
            ),
          ),
        ),
        Positioned(
          bottom: 24,
          left: 34,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.12),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(
              Icons.alarm_on_rounded,
              color: AppColors.purple,
              size: 25,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.width,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.time,
  });

  final double width;
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.11),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: iconColor, size: 21),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            time,
            style: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: AppColors.inkFaint,
            ),
          ),
        ],
      ),
    );
  }
}

class _GradientBadge extends StatelessWidget {
  const _GradientBadge({
    required this.size,
    required this.icon,
    required this.colors,
    this.iconSize,
  });

  final double size;
  final IconData icon;
  final List<Color> colors;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.34),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: iconSize ?? size * 0.44),
    );
  }
}
