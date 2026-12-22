import 'package:material_ui/material_ui.dart';

/// The CeraFlaw app mark: a porcelain tile with a crack inside camera
/// viewfinder brackets. Generated with the platform icons by
/// `tool/brand/generate_icons.py`, so the app and its launcher icon match.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});

  static const asset = 'assets/brand/ceraflaw_mark.png';

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        key: const ValueKey('brand-mark'),
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'CeraFlaw',
        // Keep layout stable if the asset is missing (for example in tests
        // that do not bundle assets).
        errorBuilder: (context, error, stack) =>
            SizedBox(width: size, height: size),
      );
}
