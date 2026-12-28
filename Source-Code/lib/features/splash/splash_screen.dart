import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_logo.dart';
import '../../state/app_scope.dart';
import '../onboarding/onboarding_screen.dart';
import '../shell/main_shell.dart';

/// Animated brand splash that initializes SQLite and reminder services before
/// routing to onboarding (first launch) or the main app shell.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.minimumDuration = const Duration(milliseconds: 2100),
  });

  final Duration minimumDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _loading;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;
  late final Animation<double> _loaderFade;

  bool _started = false;
  bool _loadingError = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _loading = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _logoScale = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOutBack),
    );
    _logoFade = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    );
    _textFade = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.32, 0.82, curve: Curves.easeOut),
    );
    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.22),
      end: Offset.zero,
    ).animate(_textFade);
    _loaderFade = CurvedAnimation(
      parent: _entrance,
      curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
    );
    _entrance.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_bootstrap());
    }
  }

  Future<void> _bootstrap() async {
    final controller = AppScope.of(context, listen: false);
    final minimumDelay = Future<void>.delayed(widget.minimumDuration);

    try {
      await Future.wait([controller.initialize(), minimumDelay]);
      if (!mounted) return;
      final destination = controller.onboardingComplete
          ? const MainShell()
          : const OnboardingScreen();
      await Navigator.of(context).pushReplacement(_fadeRoute(destination));
    } catch (_) {
      await minimumDelay.catchError((_) {});
      if (!mounted) return;
      setState(() => _loadingError = true);
    }
  }

  void _retry() {
    setState(() => _loadingError = false);
    unawaited(_bootstrap());
  }

  Route<void> _fadeRoute(Widget page) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 520),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => page,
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
    );
  }

  @override
  void dispose() {
    _entrance.dispose();
    _loading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.navyDeep,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.navyDeep,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF07132D), Color(0xFF111A52), Color(0xFF3A27B8)],
              stops: [0.0, 0.52, 1.0],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Ambient brand blooms.
              Positioned(
                top: -130,
                right: -100,
                child: _GlowBlob(
                  size: 360,
                  color: AppColors.pink.withValues(alpha: 0.30),
                ),
              ),
              Positioned(
                bottom: -140,
                left: -120,
                child: _GlowBlob(
                  size: 380,
                  color: AppColors.purpleLight.withValues(alpha: 0.36),
                ),
              ),
              Positioned(
                top: 140,
                left: -160,
                child: _GlowBlob(
                  size: 320,
                  color: AppColors.purple.withValues(alpha: 0.22),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 24,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedBuilder(
                                animation: _loading,
                                builder: (context, child) {
                                  return SizedBox(
                                    width: 196,
                                    height: 196,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        // Rotating brand ring.
                                        Transform.rotate(
                                          angle: _loading.value * 6.283185307,
                                          child: Container(
                                            width: 196,
                                            height: 196,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: SweepGradient(
                                                colors: [
                                                  Colors.white.withValues(
                                                    alpha: 0.0,
                                                  ),
                                                  AppColors.pink.withValues(
                                                    alpha: 0.9,
                                                  ),
                                                  AppColors.purpleLight
                                                      .withValues(alpha: 0.95),
                                                  Colors.white.withValues(
                                                    alpha: 0.0,
                                                  ),
                                                ],
                                                stops: const [
                                                  0.0,
                                                  0.38,
                                                  0.62,
                                                  1.0,
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        Container(
                                          width: 186,
                                          height: 186,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Color(0xFF141B58),
                                          ),
                                        ),
                                        Container(
                                          width: 176,
                                          height: 176,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.10,
                                              ),
                                            ),
                                          ),
                                        ),
                                        // Subtle pulsing halo.
                                        Transform.scale(
                                          scale: 0.96 + (_loading.value * 0.08),
                                          child: Container(
                                            width: 150,
                                            height: 150,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: AppColors.purple
                                                      .withValues(alpha: 0.45),
                                                  blurRadius: 46,
                                                  spreadRadius: 4,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        ScaleTransition(
                                          scale: _logoScale,
                                          child: FadeTransition(
                                            opacity: _logoFade,
                                            child: const AppLogo(size: 112),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 30),
                              FadeTransition(
                                opacity: _textFade,
                                child: SlideTransition(
                                  position: _textSlide,
                                  child: const AppWordmark(
                                    onDark: true,
                                    fontSize: 40,
                                    subtitle:
                                        'Bookings, payments & peace of mind.',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    FadeTransition(
                      opacity: _loaderFade,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 8, 28, 30),
                        child: _loadingError
                            ? _SplashError(onRetry: _retry)
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _LoadingBar(animation: _loading),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Preparing your workspace',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.72,
                                      ),
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlowBlob extends StatelessWidget {
  const _GlowBlob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }
}

class _LoadingBar extends StatelessWidget {
  const _LoadingBar({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      height: 5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(100),
        ),
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            // Glides from 10% to 94% and loops smoothly.
            final t = Curves.easeInOut.transform(animation.value);
            final widthFactor = 0.12 + 0.82 * (t < 0.5 ? t * 2 : (1 - t) * 2);
            return Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: widthFactor,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(100),
                    gradient: const LinearGradient(
                      colors: [AppColors.purpleLight, AppColors.pinkBright],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.pink.withValues(alpha: 0.6),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SplashError extends StatelessWidget {
  const _SplashError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.storage_rounded,
                color: AppColors.pinkBright,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                "We couldn't open your workspace",
                style: theme.textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Your data on this device is safe. Please try again.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onRetry,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.navy,
              minimumSize: const Size(0, 44),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
