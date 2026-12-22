import 'package:material_ui/material_ui.dart';

/// Minimum interactive size for factory-floor use. 48 dp is the platform
/// floor; primary inspection actions use [AppSizes.gloveTarget].
class AppSizes {
  static const minTarget = 48.0;
  static const gloveTarget = 56.0;

  /// Width at which the shell switches from bottom navigation to a rail.
  static const wideBreakpoint = 720.0;

  /// Widest a form or settings column grows on desktop, so fields and
  /// lists stay easy to scan instead of stretching across the screen.
  static const readableWidth = 880.0;

  /// List padding that centres content at [maxWidth] inside [available]
  /// width while keeping the whole page scrollable.
  static EdgeInsets readablePadding(
    double available, {
    double maxWidth = readableWidth,
    double gutter = 16,
  }) {
    final side =
        available > maxWidth + gutter * 2 ? (available - maxWidth) / 2 : gutter;
    return EdgeInsets.fromLTRB(side, gutter, side, gutter);
  }
}

class AppColors {
  /// Steel navy from the app mark. Deliberately dark and desaturated so the
  /// chrome stays quiet and the verdict and defect hues are what stand out.
  static const brandSeed = Color(0xFF24466E);

  /// Accent from the mark's viewfinder brackets (decoration only, never text).
  static const scan = Color(0xFF5CC8FF);

  // Neutral surfaces: warm porcelain by day, kiln-dark at night.
  static const porcelain = Color(0xFFF6F5F2);
  static const porcelainHigh = Color(0xFFFFFFFF);
  static const kiln = Color(0xFF0D131B);
  static const kilnHigh = Color(0xFF151E2A);
  static const outlineLight = Color(0xFFDDE1E6);
  static const outlineDark = Color(0xFF263345);

  // Brand field used behind the mark (hero, About card, launch screen).
  static const brandTop = Color(0xFF24466E);
  static const brandBottom = Color(0xFF14263F);

  /// Solid launch-screen navy shared with the native splash screens.
  static const splash = Color(0xFF1C3657);
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandTop, brandBottom],
  );

  // Defect classes. Each class also has its own marker shape (see
  // [DefectStyle]) so the colours never carry meaning on their own.
  static const edgeChip = Color(0xFFD97706); // Amber, triangle marker
  static const surfaceDefect = Color(0xFF0072B2); // Blue, circle marker
  static const lineCrack = Color(0xFF9333EA); // Violet, diamond marker

  // Verdict base hues (fills, borders, bars).
  static const pass = Color(0xFF16A34A);
  static const review = Color(0xFFD97706);
  static const fail = Color(0xFFDC2626);
  static const incomplete = Color(0xFF64748B); // Slate
  static const running = Color(0xFF0072B2); // Blue
  static const retake = Color(0xFF0E7490); // Cyan

  static Color forVerdict(String verdict) => VerdictStyle.of(verdict).color;
}

/// Visual language for a PASS / REVIEW / FAIL verdict: hue, a distinct icon
/// shape, and text colours that meet WCAG AA (4.5:1) on the tinted fill in
/// both light and dark themes.
class VerdictStyle {
  const VerdictStyle._({
    required this.key,
    required this.color,
    required this.onLight,
    required this.onDark,
    required this.icon,
    required this.headline,
    required this.guidance,
  });

  final String key;
  final Color color;
  final Color onLight;
  final Color onDark;
  final IconData icon;
  final String headline;
  final String guidance;

  static const pass = VerdictStyle._(
    key: 'PASS',
    color: AppColors.pass,
    onLight: Color(0xFF166534),
    onDark: Color(0xFF4ADE80),
    icon: Icons.check_circle,
    headline: 'Tile meets spec',
    guidance: 'No action needed. Release the tile.',
  );

  static const review = VerdictStyle._(
    key: 'REVIEW',
    color: AppColors.review,
    onLight: Color(0xFF92400E),
    onDark: Color(0xFFFBBF24),
    icon: Icons.warning_rounded,
    headline: 'Operator check needed',
    guidance: 'Borderline defect. Inspect the marked area by eye.',
  );

  static const fail = VerdictStyle._(
    key: 'FAIL',
    color: AppColors.fail,
    onLight: Color(0xFF991B1B),
    onDark: Color(0xFFF87171),
    icon: Icons.cancel,
    headline: 'Reject tile',
    guidance: 'Defect over the limit. Pull the tile from the line.',
  );

  static const incomplete = VerdictStyle._(
    key: 'INCOMPLETE',
    color: AppColors.incomplete,
    onLight: Color(0xFF334155),
    onDark: Color(0xFFCBD5E1),
    icon: Icons.help_outline,
    headline: 'Run not finished',
    guidance:
        'The camera, model or backend stopped early. Re-inspect the batch.',
  );

  static const running = VerdictStyle._(
    key: 'RUNNING',
    color: AppColors.running,
    onLight: Color(0xFF075985),
    onDark: Color(0xFF7DD3FC),
    icon: Icons.play_circle_outline,
    headline: 'Run in progress',
    guidance: 'Counts are still coming in.',
  );

  static const retake = VerdictStyle._(
    key: 'RETAKE',
    color: AppColors.retake,
    onLight: Color(0xFF155E75),
    onDark: Color(0xFF67E8F9),
    icon: Icons.camera_alt_outlined,
    headline: 'Retake photo',
    guidance:
        'This photo cannot be judged. Check the reason and take it again.',
  );

  /// Unknown values fall back to FAIL so nothing unrecognised looks safe.
  static VerdictStyle of(String verdict) => switch (verdict.toUpperCase()) {
        'PASS' => pass,
        'REVIEW' => review,
        'INCOMPLETE' => incomplete,
        'RUNNING' => running,
        'RETAKE' => retake,
        _ => fail,
      };

  /// Text/icon colour that stays readable on a tinted [color] fill.
  Color foreground(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? onDark : onLight;
}

/// Colour, marker shape and operator guidance for one defect class.
class DefectStyle {
  const DefectStyle._({
    required this.type,
    required this.label,
    required this.color,
    required this.icon,
    required this.guidance,
  });

  final String type;
  final String label;
  final Color color;
  final IconData icon;
  final String guidance;

  static const edgeChipping = DefectStyle._(
    type: 'edge_chipping',
    label: 'Edge Chipping',
    color: AppColors.edgeChip,
    icon: Icons.change_history,
    guidance: 'Check the tile edges and corners for missing glaze or body.',
  );

  static const surfaceDefect = DefectStyle._(
    type: 'surface_defect',
    label: 'Surface Defect',
    color: AppColors.surfaceDefect,
    icon: Icons.circle,
    guidance: 'Look for pinholes, spots or glaze flaws on the face.',
  );

  static const lineCrack = DefectStyle._(
    type: 'line_crack',
    label: 'Line / Crack',
    color: AppColors.lineCrack,
    icon: Icons.diamond,
    guidance: 'Tilt the tile under light to confirm the crack line.',
  );

  static const all = [edgeChipping, surfaceDefect, lineCrack];

  static DefectStyle of(String type) {
    final t = type.toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
    if (t.contains('edge') || t.contains('chip')) return edgeChipping;
    if (t.contains('crack') || t.contains('line')) return lineCrack;
    return surfaceDefect;
  }
}

class AppTheme {
  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ColorScheme _scheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final base = ColorScheme.fromSeed(
      seedColor: AppColors.brandSeed,
      brightness: brightness,
    );
    return base.copyWith(
      // Pin the brand colour itself in light mode; use a pale steel tone on
      // dark so filled buttons keep a strong contrast with their label.
      primary: dark ? const Color(0xFFA8C8F0) : AppColors.brandSeed,
      onPrimary: dark ? const Color(0xFF0B1E33) : Colors.white,
      primaryContainer:
          dark ? const Color(0xFF1E3A5C) : const Color(0xFFD6E4F7),
      onPrimaryContainer:
          dark ? const Color(0xFFD6E4F7) : const Color(0xFF0B1E33),
      surface: dark ? AppColors.kiln : AppColors.porcelain,
      surfaceContainerLowest: dark ? const Color(0xFF090E14) : Colors.white,
      surfaceContainerLow: dark ? AppColors.kilnHigh : AppColors.porcelainHigh,
      surfaceContainer:
          dark ? const Color(0xFF18222F) : const Color(0xFFF0EFEB),
      surfaceContainerHigh:
          dark ? const Color(0xFF1D2836) : const Color(0xFFEAE9E4),
      surfaceContainerHighest:
          dark ? const Color(0xFF243142) : const Color(0xFFE3E2DD),
      outlineVariant: dark ? AppColors.outlineDark : AppColors.outlineLight,
    );
  }

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = _scheme(brightness);
    const minSize = Size(64, AppSizes.minTarget);
    final radius = BorderRadius.circular(12);
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
    );
    final text = base.textTheme.copyWith(
      // Big numbers and verdicts: heavier and tighter for 1 m reading.
      headlineMedium: base.textTheme.headlineMedium
          ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineSmall: base.textTheme.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.25),
      titleLarge:
          base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium:
          base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelLarge:
          base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
        shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelMedium!.copyWith(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: text.labelMedium?.copyWith(
          fontSize: 12,
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: text.labelMedium?.copyWith(
          fontSize: 12,
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: minSize,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: minSize,
          shape: RoundedRectangleBorder(borderRadius: radius),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: minSize,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(minimumSize: minSize),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? scheme.surfaceContainerLowest : Colors.white,
        border: OutlineInputBorder(borderRadius: radius),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFFE3E2DD) : const Color(0xFF1B2533),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }
}

/// Button style for the primary action on an inspection screen: taller and
/// wider so it can be hit with work gloves.
ButtonStyle gloveButtonStyle() => FilledButton.styleFrom(
      minimumSize: const Size(160, AppSizes.gloveTarget),
      // Name the Material typeface so plain button labels keep it everywhere.
      textStyle: const TextStyle(
          fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'Roboto'),
    );

/// Compact pill for lists and tables. Carries an icon so the verdict is
/// readable without colour.
class VerdictBadge extends StatelessWidget {
  const VerdictBadge({super.key, required this.verdict});

  final String verdict;

  @override
  Widget build(BuildContext context) {
    final style = VerdictStyle.of(verdict);
    final fg = style.foreground(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: style.color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            verdict.toUpperCase(),
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w700,
              fontSize: 12,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Large verdict banner for a single result, readable from about 1 m away.
class VerdictBanner extends StatelessWidget {
  const VerdictBanner({super.key, required this.verdict, this.details});

  final String verdict;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final style = VerdictStyle.of(verdict);
    final fg = style.foreground(context);
    return Container(
      key: ValueKey('verdict-banner-${style.key}'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: style.color.withValues(alpha: 0.6)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 8, color: style.color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _content(context, style, fg),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, VerdictStyle style, Color fg) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(style.icon, color: fg, size: 44),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Verdict: ${verdict.toUpperCase()}',
                style: textTheme.headlineSmall
                    ?.copyWith(color: fg, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                '${style.headline}. ${style.guidance}',
                style: textTheme.bodyMedium
                    ?.copyWith(color: fg, fontWeight: FontWeight.w600),
              ),
              if (details != null) ...[
                const SizedBox(height: 4),
                Text(details!, style: textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Coloured marker shape for a defect class.
class DefectMarker extends StatelessWidget {
  const DefectMarker(this.style, {super.key, this.size = 14});

  final DefectStyle style;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Icon(style.icon, color: style.color, size: size);
}

/// Opens [child] as a bottom sheet on phones and as a dialog on wide screens.
Future<void> showAdaptiveDetail(
  BuildContext context, {
  required String title,
  required Widget child,
}) {
  final wide = MediaQuery.sizeOf(context).width >= AppSizes.wideBreakpoint;
  Widget body(BuildContext ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          child,
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('detail-close'),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      );

  if (wide) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: body(ctx),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: body(ctx),
      ),
    ),
  );
}
