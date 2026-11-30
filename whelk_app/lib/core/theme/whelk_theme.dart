import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class WhelkColors {
  static const obsidian = Color(0xFF0B0E11);
  static const ink = Color(0xFF13181C);
  static const cream = Color(0xFFF2EFE9);
  static const mutedCream = Color(0xFFA0A7AD);
  static const vermilion = Color(0xFFE5533C);
  static const mint = Color(0xFF4ADE80);
}

class WhelkTheme {
  static ThemeData dark() {
    final baseText = GoogleFonts.spaceGroteskTextTheme(ThemeData.dark().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: WhelkColors.obsidian,
      colorScheme: const ColorScheme.dark(
        primary: WhelkColors.vermilion,
        onPrimary: WhelkColors.cream,
        secondary: WhelkColors.cream,
        surface: WhelkColors.ink,
        onSurface: WhelkColors.cream,
      ),
      textTheme: baseText.apply(
        bodyColor: WhelkColors.cream,
        displayColor: WhelkColors.cream,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: GoogleFonts.spaceGrotesk(
          color: WhelkColors.cream,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
        iconTheme: const IconThemeData(color: WhelkColors.cream),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: WhelkColors.vermilion,
          foregroundColor: WhelkColors.cream,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: WhelkColors.cream,
          side: BorderSide(color: WhelkColors.cream.withValues(alpha: 0.22)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w500),
        ),
      ),
    );
  }

  static TextStyle mono({
    double size = 12,
    Color color = WhelkColors.mutedCream,
    FontWeight weight = FontWeight.w400,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      color: color,
      fontWeight: weight,
    );
  }
}

/// Soft fluid ambient orbs behind translucent glass surfaces
class LucentBackground extends StatelessWidget {
  final Widget child;
  const LucentBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(color: WhelkColors.obsidian),
        Positioned(
          top: -90,
          right: -70,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  WhelkColors.vermilion.withValues(alpha: 0.22),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -110,
          left: -80,
          child: Container(
            width: 320,
            height: 320,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  WhelkColors.cream.withValues(alpha: 0.08),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Reusable frosted glass card for all Whelk modules
class LucentCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  const LucentCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 22,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            color: WhelkColors.cream.withValues(alpha: 0.055),
            border: Border.all(
              color: WhelkColors.cream.withValues(alpha: 0.12),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}