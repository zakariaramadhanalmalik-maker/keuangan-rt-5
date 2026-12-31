import 'package:flutter/material.dart';

import '../../core/theme/design_tokens.dart';

/// Kartu putih berbingkai tipis sesuai estetika `CONTOH TAMPILAN APLIKASI.jpeg`.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(DesignTokens.space16),
    this.borderColor = DesignTokens.borderSubtle,
    this.backgroundColor = DesignTokens.surfaceWhite,
    this.borderRadius = DesignTokens.radiusLarge,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final Color backgroundColor;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget container = Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor),
        boxShadow: DesignTokens.cardShadow,
      ),
      child: Padding(padding: padding, child: child),
    );

    if (onTap == null) {
      return container;
    }

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(borderRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius),
        child: container,
      ),
    );
  }
}
