import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';

class SosConcentricButton extends StatefulWidget {
  final VoidCallback onTrigger;
  final double size;

  const SosConcentricButton({
    super.key,
    required this.onTrigger,
    this.size = 130,
  });

  @override
  State<SosConcentricButton> createState() => _SosConcentricButtonState();
}

class _SosConcentricButtonState extends State<SosConcentricButton>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  late AnimationController _holdController;
  bool _isHolding = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _pulseAnimation = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOutQuad,
    );

    _holdController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );

    _holdController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        HapticFeedback.heavyImpact();
        setState(() {
          _isHolding = false;
        });
        _holdController.reset();
        widget.onTrigger();
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _holdController.dispose();
    super.dispose();
  }

  void _startHolding() {
    HapticFeedback.lightImpact();
    setState(() {
      _isHolding = true;
    });
    _holdController.forward(from: 0.0);
  }

  void _cancelHolding() {
    if (_isHolding) {
      if (_holdController.value < 0.15 && mounted) {
        // Quick tap: Provide user feedback that a 3-second hold is required
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Press and hold for 3 seconds to activate Emergency SOS'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      setState(() {
        _isHolding = false;
      });
      _holdController.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_pulseAnimation, _holdController]),
      builder: (context, child) {
        final pulseVal = _pulseAnimation.value;
        final holdProgress = _holdController.value;
        final secondsLeft = (3.0 * (1.0 - holdProgress)).ceil();

        return Listener(
          onPointerDown: (_) => _startHolding(),
          onPointerUp: (_) => _cancelHolding(),
          onPointerCancel: (_) => _cancelHolding(),
          child: SizedBox(
            width: widget.size + 48,
            height: widget.size + 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Outer feather-soft ambient ring
                Container(
                  width: widget.size + (36 * (1.0 + (_isHolding ? holdProgress * 0.4 : pulseVal * 0.3))),
                  height: widget.size + (36 * (1.0 + (_isHolding ? holdProgress * 0.4 : pulseVal * 0.3))),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primarySos.withValues(
                      alpha: _isHolding ? 0.25 : 0.08 * pulseVal,
                    ),
                  ),
                ),

                // Intermediate translucent halo ring
                Container(
                  width: widget.size + (18 * (1.0 + (_isHolding ? holdProgress * 0.3 : pulseVal * 0.2))),
                  height: widget.size + (18 * (1.0 + (_isHolding ? holdProgress * 0.3 : pulseVal * 0.2))),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primarySos.withValues(
                      alpha: _isHolding ? 0.3 : 0.15,
                    ),
                    border: Border.all(
                      color: AppColors.primarySos.withValues(
                        alpha: _isHolding ? 0.6 : 0.25,
                      ),
                      width: 1.5,
                    ),
                  ),
                ),

                // Circular countdown progress track (Visible during hold)
                if (_isHolding)
                  SizedBox(
                    width: widget.size + 14,
                    height: widget.size + 14,
                    child: CircularProgressIndicator(
                      value: holdProgress,
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      backgroundColor: Colors.white30,
                      valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  ),

                // Core solid emergency disc
                Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: _isHolding
                          ? const [
                              Color(0xFFFF3B2B),
                              Color(0xFFE6200E),
                              Color(0xFFB51000),
                            ]
                          : const [
                              Color(0xFFFF6252),
                              AppColors.primarySos,
                              Color(0xFFDC2C1E),
                            ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(_isHolding ? 0x99FF3B2B : 0x66FF4B3A),
                        offset: const Offset(0, 10),
                        blurRadius: _isHolding ? 36 : 28,
                        spreadRadius: _isHolding ? 6 : 2,
                      ),
                    ],
                  ),
                  child: Center(
                    child: _isHolding
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '$secondsLeft',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 36,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              const Text(
                                'HOLDING...',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ],
                          )
                        : const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.emergency_share_rounded,
                                color: Colors.white,
                                size: 34,
                              ),
                              SizedBox(height: 4),
                              Text(
                                'SOS',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.0,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
