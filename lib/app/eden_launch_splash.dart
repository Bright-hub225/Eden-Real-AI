import 'package:flutter/material.dart';

class EdenLaunchSplash extends StatefulWidget {
  const EdenLaunchSplash({
    required this.child,
    required this.homeReady,
    super.key,
  });

  final Widget child;
  final bool homeReady;

  @override
  State<EdenLaunchSplash> createState() => _EdenLaunchSplashState();
}

class _EdenLaunchSplashState extends State<EdenLaunchSplash>
    with SingleTickerProviderStateMixin {
  static const _sweepCount = 3;
  static const _sweepDuration = Duration(milliseconds: 800);

  late final AnimationController _shineController;
  var _completedSweeps = 0;
  var _animationFinished = false;
  var _visible = true;

  @override
  void initState() {
    super.initState();
    _shineController = AnimationController(
      vsync: this,
      duration: _sweepDuration,
    )..addStatusListener(_onAnimationStatus);
    _shineController.forward();
  }

  @override
  void didUpdateWidget(covariant EdenLaunchSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.homeReady && widget.homeReady && _animationFinished) {
      _hideSplash();
    }
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _completedSweeps++;
    if (_completedSweeps < _sweepCount) {
      _shineController.forward(from: 0);
      return;
    }
    _animationFinished = true;
    setState(() {
      if (widget.homeReady) _visible = false;
    });
  }

  void _hideSplash() {
    if (!_visible) return;
    setState(() => _visible = false);
  }

  @override
  void dispose() {
    _shineController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_visible)
          Positioned.fill(
            child: Semantics(
              liveRegion: true,
              label: 'EDEN is loading',
              child: AbsorbPointer(
                child: ColoredBox(
                  key: const ValueKey('eden-launch-background'),
                  color: theme.scaffoldBackgroundColor,
                  child: SafeArea(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Center(
                          child: FractionallySizedBox(
                            widthFactor: 0.88,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 620),
                              child: ClipRRect(
                                key: const ValueKey('eden-launch-logo-clip'),
                                borderRadius: BorderRadius.circular(24),
                                child: AnimatedBuilder(
                                  animation: _shineController,
                                  builder: (context, child) => ShaderMask(
                                    blendMode: BlendMode.srcATop,
                                    shaderCallback: (bounds) => LinearGradient(
                                      begin: Alignment(
                                        -1.35 + 4.7 * _shineController.value,
                                        0,
                                      ),
                                      end: Alignment(
                                        -0.65 + 4.7 * _shineController.value,
                                        0,
                                      ),
                                      colors: [
                                        Colors.transparent,
                                        Colors.transparent,
                                        Colors.white.withValues(alpha: 0.45),
                                        Colors.transparent,
                                        Colors.white.withValues(alpha: 0.98),
                                        Colors.white.withValues(alpha: 0.65),
                                        Colors.transparent,
                                        Colors.white.withValues(alpha: 0.45),
                                        Colors.transparent,
                                        Colors.transparent,
                                      ],
                                      stops: const [
                                        0,
                                        0.34,
                                        0.37,
                                        0.39,
                                        0.5,
                                        0.52,
                                        0.54,
                                        0.61,
                                        0.63,
                                        1,
                                      ],
                                    ).createShader(bounds),
                                    child: child,
                                  ),
                                  child: Image.asset(
                                    'assets/branding/eden_neon_logo.png',
                                    key: const ValueKey('eden-launch-logo'),
                                    fit: BoxFit.contain,
                                    excludeFromSemantics: true,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_animationFinished && !widget.homeReady)
                          Positioned(
                            bottom: 32,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
