import 'package:flutter/material.dart';

class EdenBrandIcon extends StatelessWidget {
  const EdenBrandIcon({super.key, this.size});

  static const _assetPath = 'assets/eden_brand_mark.png';

  final double? size;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final theme = Theme.of(context);
    final iconColor =
        iconTheme.color ?? theme.iconTheme.color ?? theme.colorScheme.onSurface;
    final opacity = iconTheme.opacity ?? 1;

    return ImageIcon(
      const AssetImage(_assetPath),
      size: size ?? iconTheme.size ?? 24,
      color: iconColor.withValues(alpha: iconColor.a * opacity),
    );
  }
}
