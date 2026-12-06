import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../theme/liquid_glass_theme.dart';

/// Apple-inspired translucent glass segmented control with a fluid gliding
/// selected pill capsule, specular light-catching borders, and haptic feedback.
class GlassSegmentedControl<T> extends StatelessWidget {
  final List<T> values;
  final T selectedValue;
  final ValueChanged<T> onValueChanged;
  final Map<T, String> labels;
  final Map<T, IconData>? icons;
  final double height;
  final EdgeInsetsGeometry margin;

  const GlassSegmentedControl({
    super.key,
    required this.values,
    required this.selectedValue,
    required this.onValueChanged,
    required this.labels,
    this.icons,
    this.height = 44.0,
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final selectedIndex = values.indexOf(selectedValue);

    return Container(
      margin: margin,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
        boxShadow: LiquidGlassTheme.elevationSubtle,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: LiquidGlassTheme.blurStandard,
            sigmaY: LiquidGlassTheme.blurStandard,
          ),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.glassBackgroundSubtle,
              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
              border: Border.all(
                color: AppColors.glassBorder,
                width: 1.0,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final totalWidth = constraints.maxWidth;
                final segmentWidth = totalWidth / values.length;
                final selectedLeft = (selectedIndex >= 0 ? selectedIndex : 0) * segmentWidth;

                return Stack(
                  children: [
                    // Fluid Gliding Inset Pill Capsule
                    AnimatedPositioned(
                      duration: LiquidGlassTheme.durationGlide,
                      curve: LiquidGlassTheme.curveSpring,
                      left: selectedLeft,
                      width: segmentWidth,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                          border: Border.all(
                            color: const Color(0x66FFFFFF),
                            width: 1.0,
                          ),
                          boxShadow: LiquidGlassTheme.insetPillShadow,
                        ),
                      ),
                    ),

                    // Touch Segments
                    Row(
                      children: values.map((val) {
                        final isSelected = val == selectedValue;
                        final label = labels[val] ?? val.toString();
                        final icon = icons?[val];

                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              if (val != selectedValue) {
                                HapticFeedback.selectionClick();
                                onValueChanged(val);
                              }
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (icon != null) ...[
                                        Icon(
                                          icon,
                                          size: 16,
                                          color: isSelected
                                              ? AppColors.obsidianText
                                              : AppColors.secondaryText,
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      AnimatedDefaultTextStyle(
                                        duration: LiquidGlassTheme.durationFast,
                                        style: TextStyle(
                                          color: isSelected
                                              ? AppColors.obsidianText
                                              : AppColors.secondaryText,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          fontSize: 13,
                                          letterSpacing: 0.2,
                                        ),
                                        child: Text(label),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
