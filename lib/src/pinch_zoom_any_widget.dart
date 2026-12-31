import 'package:flutter/material.dart';

/// A widget that wraps any child and adds pinch-to-zoom, pan,
/// double-tap to zoom, and double-tap to reset functionality.
///
/// The child's resting scale is `1.0`, or the nearest value allowed by
/// [minScale] and [maxScale]. Panning is limited so that the zoomed child
/// always covers its original bounds.
class PinchZoomAny extends StatefulWidget {
  /// The widget to make zoomable.
  final Widget child;

  /// Minimum allowed scale. Defaults to `1.0`.
  final double minScale;

  /// Maximum allowed scale. Defaults to `4.0`.
  final double maxScale;

  /// Scale level jumped to on double-tap (when not already zoomed).
  /// Defaults to `2.0`.
  final double doubleTapScale;

  /// If `true`, the widget snaps back to its resting scale and position
  /// when the user lifts all fingers. Defaults to `false`.
  final bool resetOnRelease;

  /// Clipping behaviour applied to the zoomed child. Defaults to
  /// [Clip.hardEdge].
  final Clip clipBehavior;

  /// Called whenever the scale changes. Not called for pans that leave the
  /// scale untouched.
  final ValueChanged<double>? onScaleChanged;

  /// Creates a widget that makes [child] zoomable.
  const PinchZoomAny({
    super.key,
    required this.child,
    this.minScale = 1.0,
    this.maxScale = 4.0,
    this.doubleTapScale = 2.0,
    this.resetOnRelease = false,
    this.clipBehavior = Clip.hardEdge,
    this.onScaleChanged,
  }) : assert(minScale > 0, 'minScale must be greater than 0'),
       assert(maxScale >= minScale, 'maxScale must be >= minScale'),
       assert(
         doubleTapScale >= minScale && doubleTapScale <= maxScale,
         'doubleTapScale must be between minScale and maxScale',
       );

  @override
  State<PinchZoomAny> createState() => _PinchZoomAnyState();
}

class _PinchZoomAnyState extends State<PinchZoomAny>
    with SingleTickerProviderStateMixin {
  // Current transformation: the child is scaled around its centre, then
  // moved by _offset.
  late double _scale = _restScale;
  Offset _offset = Offset.zero;

  // Gesture tracking
  double _initialScale = 1.0;
  Offset _lastFocalPoint = Offset.zero;
  final Set<int> _pointers = <int>{};
  bool _resetPending = false;

  // Snap-back and double-tap animation
  late final AnimationController _animationController;
  late final CurvedAnimation _curve;
  Tween<double>? _scaleTween;
  Tween<Offset>? _offsetTween;

  /// The un-zoomed scale: 1.0, or the closest value the limits allow.
  double get _restScale => 1.0.clamp(widget.minScale, widget.maxScale);

  bool get _isAtRest => _scale == _restScale && _offset == Offset.zero;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..addListener(_onAnimationTick);
    _curve = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _curve.dispose();
    _animationController.dispose();
    super.dispose();
  }

  // ── Transformation ───────────────────────────────────────────────────────

  void _setTransform(double scale, Offset offset) {
    final bool scaleChanged = scale != _scale;
    setState(() {
      _scale = scale;
      _offset = offset;
    });
    if (scaleChanged) widget.onScaleChanged?.call(scale);
  }

  /// Limits [offset] so the scaled child keeps covering its own bounds.
  /// A child scaled below 1.0 stays centred.
  Offset _clampOffset(Offset offset, double scale) {
    if (scale <= 1.0) return Offset.zero;
    final Offset limit = context.size!.center(Offset.zero) * (scale - 1.0);
    return Offset(
      offset.dx.clamp(-limit.dx, limit.dx),
      offset.dy.clamp(-limit.dy, limit.dy),
    );
  }

  // ── Animation ────────────────────────────────────────────────────────────

  void _animateTo(double targetScale) {
    _scaleTween = Tween<double>(begin: _scale, end: targetScale);
    _offsetTween = Tween<Offset>(begin: _offset, end: Offset.zero);
    _animationController.forward(from: 0);
  }

  void _onAnimationTick() {
    _setTransform(
      _scaleTween!.evaluate(_curve),
      _offsetTween!.evaluate(_curve),
    );
  }

  // ── Gesture handlers ─────────────────────────────────────────────────────

  /// Converts a local position to one relative to the widget's centre, which
  /// is the origin of the transform.
  Offset _fromCentre(Offset local) => local - context.size!.center(Offset.zero);

  void _onScaleStart(ScaleStartDetails details) {
    _animationController.stop();
    _resetPending = widget.resetOnRelease;
    _initialScale = _scale;
    _lastFocalPoint = _fromCentre(details.localFocalPoint);
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final double newScale = (_initialScale * details.scale).clamp(
      widget.minScale,
      widget.maxScale,
    );
    final Offset focalPoint = _fromCentre(details.localFocalPoint);

    // Keep the content that was under the previous focal point under the
    // current one. Using the clamped scale stops drift at the zoom limits.
    final Offset newOffset =
        focalPoint - (_lastFocalPoint - _offset) * (newScale / _scale);

    _lastFocalPoint = focalPoint;
    _setTransform(newScale, _clampOffset(newOffset, newScale));
  }

  void _onScaleEnd(ScaleEndDetails details) => _resetIfReleased();

  void _onPointerGone(PointerEvent event) {
    _pointers.remove(event.pointer);
    _resetIfReleased();
  }

  /// Runs the [PinchZoomAny.resetOnRelease] animation once no finger is left.
  ///
  /// The scale gesture also ends when only one of several fingers lifts, and
  /// does not end again if the last one lifts without moving, so raw pointers
  /// are tracked too. Trackpad gestures have no pointers and rely on
  /// [_onScaleEnd].
  void _resetIfReleased() {
    if (!_resetPending || _pointers.isNotEmpty) return;
    _resetPending = false;
    if (!_isAtRest) _animateTo(_restScale);
  }

  void _onDoubleTap() {
    _animateTo(_isAtRest ? widget.doubleTapScale : _restScale);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) => _pointers.add(event.pointer),
      onPointerUp: _onPointerGone,
      onPointerCancel: _onPointerGone,
      child: GestureDetector(
        onDoubleTap: _onDoubleTap,
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onScaleEnd: _onScaleEnd,
        child: ClipRect(
          clipBehavior: widget.clipBehavior,
          child: Transform(
            transform: Matrix4.identity()
              ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
              ..scaleByDouble(_scale, _scale, 1, 1),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
