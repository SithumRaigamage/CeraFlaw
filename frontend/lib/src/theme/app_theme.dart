import 'package:material_ui/material_ui.dart';

class AppColors {
  static const brandSeed = Color(0xFF0F4C5C);
  static const edgeChip = Color(0xFFD97706); // Amber (color-blind safe)
  static const surfaceDefect = Color(0xFF0891B2); // Teal
  static const lineCrack = Color(0xFFDC2626); // Crimson

  static const pass = Color(0xFF16A34A);
  static const review = Color(0xFFD97706);
  static const fail = Color(0xFFDC2626);

  static Color forVerdict(String verdict) => switch (verdict.toUpperCase()) {
        'PASS' => pass,
        'REVIEW' => review,
        _ => fail,
      };
}

class AppTheme {
  static ThemeData light() => ThemeData(
        useMaterial3: true,
        colorSchemeSeed: AppColors.brandSeed,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF4F7F9),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
        ),
      );

  static ThemeData dark() => ThemeData(
        useMaterial3: true,
        colorSchemeSeed: AppColors.brandSeed,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E1419),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF1E293B)),
          ),
        ),
      );
}

class VerdictBadge extends StatelessWidget {
  const VerdictBadge({super.key, required this.verdict});

  final String verdict;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.forVerdict(verdict);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        verdict.toUpperCase(),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
