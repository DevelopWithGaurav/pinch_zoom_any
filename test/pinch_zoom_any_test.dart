import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinch_zoom_any/pinch_zoom_any.dart';

const _childKey = Key('child');
const _childSize = 200.0;

// The test surface is 800x600 and the child is centred in it.
const _centre = Offset(400, 300);

Future<void> _pump(
  WidgetTester tester, {
  double minScale = 1.0,
  double maxScale = 4.0,
  double doubleTapScale = 2.0,
  bool resetOnRelease = false,
  ValueChanged<double>? onScaleChanged,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: PinchZoomAny(
          minScale: minScale,
          maxScale: maxScale,
          doubleTapScale: doubleTapScale,
          resetOnRelease: resetOnRelease,
          onScaleChanged: onScaleChanged,
          child: const SizedBox(
            key: _childKey,
            width: _childSize,
            height: _childSize,
            child: ColoredBox(color: Colors.red),
          ),
        ),
      ),
    ),
  );
}

const _pinchTolerance = 1.0;

Rect _rect(WidgetTester tester) => tester.getRect(find.byKey(_childKey));

double _scale(WidgetTester tester) => _rect(tester).width / _childSize;

void _expectCentre(
  WidgetTester tester,
  Offset expected, {
  double tolerance = 0.01,
}) {
  expect((_rect(tester).center - expected).distance, lessThan(tolerance));
}

/// Moves two fingers from [from] to [to] pixels either side of [focal], and
/// leaves them down.
///
/// The fingers move one after the other, so the focal point wobbles by up to
/// half a step. Small steps keep the resulting error below [_pinchTolerance].
Future<List<TestGesture>> _pinch(
  WidgetTester tester, {
  Offset focal = _centre,
  required double from,
  required double to,
}) async {
  final left = await tester.startGesture(focal - Offset(from, 0), pointer: 7);
  final right = await tester.startGesture(focal + Offset(from, 0), pointer: 8);
  for (var i = 1; i <= 200; i++) {
    final distance = Offset(from + (to - from) * i / 200, 0);
    await left.moveTo(focal - distance);
    await right.moveTo(focal + distance);
    await tester.pump(const Duration(milliseconds: 16));
  }
  return [left, right];
}

Future<void> _release(WidgetTester tester, List<TestGesture> fingers) async {
  for (final finger in fingers) {
    await finger.up();
  }
  await tester.pumpAndSettle();
}

Future<void> _doubleTap(WidgetTester tester) async {
  await tester.tapAt(_centre);
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tapAt(_centre);
  await tester.pumpAndSettle();
}

void main() {
  group('constructor', () {
    test('throws if minScale <= 0', () {
      expect(
        () => PinchZoomAny(minScale: 0, child: const SizedBox()),
        throwsAssertionError,
      );
    });

    test('throws if maxScale < minScale', () {
      expect(
        () => PinchZoomAny(minScale: 2, maxScale: 1, child: const SizedBox()),
        throwsAssertionError,
      );
    });

    test('throws if doubleTapScale is out of range', () {
      expect(
        () => PinchZoomAny(
          maxScale: 3,
          doubleTapScale: 5,
          child: const SizedBox(),
        ),
        throwsAssertionError,
      );
    });

    test('has the documented defaults', () {
      const widget = PinchZoomAny(child: SizedBox());
      expect(widget.minScale, 1.0);
      expect(widget.maxScale, 4.0);
      expect(widget.doubleTapScale, 2.0);
      expect(widget.resetOnRelease, false);
      expect(widget.clipBehavior, Clip.hardEdge);
    });
  });

  group('pinch', () {
    testWidgets('at the centre zooms without moving the child', (tester) async {
      await _pump(tester);
      final fingers = await _pinch(tester, from: 20, to: 60);
      expect(_scale(tester), greaterThan(1.3));
      _expectCentre(tester, _centre, tolerance: _pinchTolerance);

      final scale = _scale(tester);
      await _release(tester, fingers);
      expect(_scale(tester), scale);
    });

    testWidgets('off-centre keeps the focal point in place', (tester) async {
      await _pump(tester);
      const focal = Offset(440, 330);
      final fingers = await _pinch(tester, focal: focal, from: 20, to: 50);
      final scale = _scale(tester);
      expect(scale, greaterThan(1.2));
      _expectCentre(
        tester,
        focal + (_centre - focal) * scale,
        tolerance: _pinchTolerance,
      );
      await _release(tester, fingers);
    });

    testWidgets('past maxScale stops without drifting', (tester) async {
      await _pump(tester, maxScale: 2);
      final fingers = await _pinch(tester, from: 10, to: 90);
      expect(_scale(tester), closeTo(2, 0.001));
      _expectCentre(tester, _centre, tolerance: _pinchTolerance);
      await _release(tester, fingers);
    });

    testWidgets('below minScale stops at minScale', (tester) async {
      await _pump(tester, minScale: 0.5);
      final fingers = await _pinch(tester, from: 90, to: 10);
      expect(_scale(tester), closeTo(0.5, 0.001));
      _expectCentre(tester, _centre, tolerance: _pinchTolerance);
      await _release(tester, fingers);
    });
  });

  group('pan', () {
    testWidgets('does not move an un-zoomed child', (tester) async {
      await _pump(tester);
      await tester.dragFrom(_centre, const Offset(300, 0));
      await tester.pumpAndSettle();
      _expectCentre(tester, _centre);
    });

    testWidgets('moves a zoomed child up to its edges', (tester) async {
      await _pump(tester);
      await _doubleTap(tester);

      final finger = await tester.startGesture(_centre);
      await finger.moveBy(const Offset(50, 0)); // Consumed by touch slop.
      await tester.pump();
      final start = _rect(tester).center;
      await finger.moveBy(const Offset(30, 0));
      await tester.pump();
      _expectCentre(tester, start + const Offset(30, 0));

      await finger.moveBy(const Offset(300, 0));
      await tester.pump();
      _expectCentre(tester, _centre + const Offset(100, 0));
      await finger.up();
      await tester.pumpAndSettle();
    });
  });

  group('double-tap', () {
    testWidgets('zooms to doubleTapScale, then resets', (tester) async {
      await _pump(tester, doubleTapScale: 2.5);
      await _doubleTap(tester);
      expect(_scale(tester), closeTo(2.5, 0.001));
      await _doubleTap(tester);
      expect(_scale(tester), closeTo(1, 0.001));
      _expectCentre(tester, _centre);
    });

    testWidgets('toggles around 1.0 when minScale is below 1', (tester) async {
      await _pump(tester, minScale: 0.5);
      await _doubleTap(tester);
      expect(_scale(tester), closeTo(2, 0.001));
      await _doubleTap(tester);
      expect(_scale(tester), closeTo(1, 0.001));
    });
  });

  testWidgets('starts at minScale when minScale is above 1', (tester) async {
    await _pump(tester, minScale: 1.5);
    expect(_scale(tester), closeTo(1.5, 0.001));
  });

  group('resetOnRelease', () {
    testWidgets('waits for the last finger, even if it stays still', (
      tester,
    ) async {
      await _pump(tester, resetOnRelease: true);
      final fingers = await _pinch(tester, from: 20, to: 60);
      final scale = _scale(tester);

      await fingers[1].up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_scale(tester), scale);

      await fingers[0].up();
      await tester.pumpAndSettle();
      expect(_scale(tester), closeTo(1, 0.001));
      _expectCentre(tester, _centre);
    });

    testWidgets('resets after a trackpad pinch', (tester) async {
      await _pump(tester, resetOnRelease: true);
      final trackpad = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await trackpad.panZoomStart(_centre);
      await trackpad.panZoomUpdate(_centre, scale: 1.5);
      await tester.pump();
      await trackpad.panZoomUpdate(_centre, scale: 2);
      await tester.pump();
      expect(_scale(tester), greaterThan(1.2));

      await trackpad.panZoomEnd();
      await tester.pumpAndSettle();
      expect(_scale(tester), closeTo(1, 0.001));
    });

    testWidgets('leaves double-tap zoom in place', (tester) async {
      await _pump(tester, resetOnRelease: true);
      await _doubleTap(tester);
      expect(_scale(tester), closeTo(2, 0.001));
    });
  });

  group('onScaleChanged', () {
    testWidgets('reports scale changes but not pans', (tester) async {
      final scales = <double>[];
      await _pump(tester, onScaleChanged: scales.add);
      expect(scales, isEmpty);

      await _doubleTap(tester);
      expect(scales.last, closeTo(2, 0.001));

      scales.clear();
      await tester.dragFrom(_centre, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(_rect(tester).center.dx, greaterThan(_centre.dx));
      expect(scales, isEmpty);
    });
  });
}
