import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../theme/liquid_glass_theme.dart';

class LiquidGlassNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTabSelected;

  const LiquidGlassNav({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
  });

  static const List<_NavDestination> _destinations = [
    _NavDestination(icon: Icons.home_rounded, label: 'Home'),
    _NavDestination(icon: Icons.chat_bubble_rounded, label: 'Chat'),
    _NavDestination(icon: Icons.map_rounded, label: 'Map'),
    _NavDestination(icon: Icons.people_alt_rounded, label: 'Contacts'),
    _NavDestination(icon: Icons.settings_rounded, label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final bottomPadding = max(18.0, bottomInset + 8.0);

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(left: 18, right: 18, bottom: bottomPadding),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
            boxShadow: LiquidGlassTheme.elevationFloating,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: LiquidGlassTheme.blurFloating,
                sigmaY: LiquidGlassTheme.blurFloating,
              ),
              child: Container(
                height: 66,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.glassBackground,
                  borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                  border: Border.all(
                    color: AppColors.glassBorderSpecular,
                    width: 1.2,
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final totalWidth = constraints.maxWidth;
                    const activeWidth = 106.0;
                    final inactiveWidth = (totalWidth - activeWidth) / (_destinations.length - 1);

                    // Calculate selected gliding indicator position
                    final selectedLeft = currentIndex * inactiveWidth;

                    return Stack(
                      children: [
                        // Gliding Inset Obsidian Pill Highlight
                        AnimatedPositioned(
                          duration: LiquidGlassTheme.durationGlide,
                          curve: LiquidGlassTheme.curveSpring,
                          left: selectedLeft,
                          width: activeWidth,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.obsidianText,
                              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x38000000),
                                  offset: Offset(0, 4),
                                  blurRadius: 10,
                                  spreadRadius: 0,
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Destination Touch Targets
                        for (int i = 0; i < _destinations.length; i++)
                          _buildNavItem(
                            index: i,
                            totalWidth: totalWidth,
                            activeWidth: activeWidth,
                            inactiveWidth: inactiveWidth,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required double totalWidth,
    required double activeWidth,
    required double inactiveWidth,
  }) {
    final isSelected = index == currentIndex;
    final dest = _destinations[index];

    // Compute animated slot geometry
    double itemLeft;
    double itemWidth;

    if (index < currentIndex) {
      itemLeft = index * inactiveWidth;
      itemWidth = inactiveWidth;
    } else if (index == currentIndex) {
      itemLeft = currentIndex * inactiveWidth;
      itemWidth = activeWidth;
    } else {
      itemLeft = currentIndex * inactiveWidth + activeWidth + (index - currentIndex - 1) * inactiveWidth;
      itemWidth = inactiveWidth;
    }

    return AnimatedPositioned(
      duration: LiquidGlassTheme.durationGlide,
      curve: LiquidGlassTheme.curveSpring,
      left: itemLeft,
      width: itemWidth,
      top: 0,
      bottom: 0,
      child: GestureDetector(
        onTap: () {
          if (!isSelected) {
            HapticFeedback.selectionClick();
            onTabSelected(index);
          }
        },
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: ClipRect(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    dest.icon,
                    size: 21,
                    color: isSelected ? Colors.white : AppColors.mutedText,
                  ),
                  if (isSelected) ...[
                    const SizedBox(width: 6),
                    AnimatedOpacity(
                      duration: LiquidGlassTheme.durationFast,
                      opacity: isSelected ? 1.0 : 0.0,
                      child: Text(
                        dest.label,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavDestination {
  final IconData icon;
  final String label;

  const _NavDestination({
    required this.icon,
    required this.label,
  });
}
