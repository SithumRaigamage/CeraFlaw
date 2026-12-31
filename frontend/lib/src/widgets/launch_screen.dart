import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Branded screen shown while settings load at start-up.
///
/// It draws the same thing as the native Android, iOS and Web splash (the
/// mark's glyph, 160 dp, centred on [AppColors.splash]), so the hand-over has
/// no jump or white flash. On macOS, Windows and Linux, which have no native
/// splash, it is the splash. The name fades in below the glyph without moving
/// it.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key, this.message});

  /// What the app is waiting for. Shown after a moment, so a quick start does
  /// not flash it.
  final String? message;

  static const glyphAsset = 'assets/brand/ceraflaw_glyph.png';

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          key: const ValueKey('launch-screen'),
          color: AppColors.splash,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Image.asset(
                glyphAsset,
                width: 160,
                height: 160,
                semanticLabel: 'CeraFlaw is loading',
                errorBuilder: (context, error, stack) =>
                    const SizedBox(width: 160, height: 160),
              ),
              if (message case final text?)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 48,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1600),
                    curve: const Interval(0.75, 1),
                    builder: (context, t, child) =>
                        Opacity(opacity: t, child: child),
                    child: Text(
                      text,
                      key: const ValueKey('launch-message'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        height: 1.4,
                        fontFamily: 'Roboto',
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              Positioned.fill(
                child: Align(
                  alignment: const Alignment(0, 0.42),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 400),
                    builder: (context, t, child) =>
                        Opacity(opacity: t, child: child),
                    child: const Text(
                      'CeraFlaw',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        fontFamily: 'Roboto',
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
