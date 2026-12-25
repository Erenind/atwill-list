import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

class SvgIcon extends StatelessWidget {
  const SvgIcon(
    this.assetName, {
    super.key,
    this.size = 20,
    this.color,
    this.semanticLabel,
  });

  final String assetName;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    return SvgPicture.asset(
      assetName,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(effectiveColor, BlendMode.srcIn),
      semanticsLabel: semanticLabel,
    );
  }
}
