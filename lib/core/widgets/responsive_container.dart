import 'package:flutter/material.dart';

/// Shared responsive layout breakpoints and centering wrapper for tablet and landscape screens.
class ResponsiveBreakpoints {
  ResponsiveBreakpoints._();

  static const double tablet = 600;
  static const double twoColumn = 700;
  static const double wideGrid = 750;
  static const double desktop = 840;
}

/// Centers its child within [maxWidth] and applies adaptive horizontal padding
/// (16dp on phones, 24dp on 600–839dp tablets, 32dp on >= 840dp wide screens).
class ResponsiveContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final bool applyAdaptiveHorizontalPadding;

  const ResponsiveContainer({
    super.key,
    required this.child,
    this.maxWidth = 840,
    this.padding,
    this.applyAdaptiveHorizontalPadding = true,
  });

  static double adaptiveHorizontalPadding(double width) {
    if (width >= ResponsiveBreakpoints.desktop) return 32;
    if (width >= ResponsiveBreakpoints.tablet) return 24;
    return 16;
  }

  static bool isTabletWidth(double width) => width >= ResponsiveBreakpoints.tablet;
  static bool isTwoColumnWidth(double width) => width >= ResponsiveBreakpoints.twoColumn;
  static bool isDesktopWidth(double width) => width >= ResponsiveBreakpoints.desktop;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPad = applyAdaptiveHorizontalPadding
        ? adaptiveHorizontalPadding(screenWidth)
        : 0.0;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? EdgeInsets.symmetric(horizontal: horizontalPad),
          child: child,
        ),
      ),
    );
  }
}
