## 0.1.0

Behaviour changes:

* Panning is now limited to the edges of the zoomed child, so it can no longer be dragged out of view. At 1× it does not move.
* With `minScale` below 1.0, double-tap now toggles between 1× and `doubleTapScale`, and resets go to 1× instead of `minScale`.
* With `minScale` above 1.0, the child now starts at `minScale`.
* `onScaleChanged` is no longer called for pans that leave the scale unchanged.

Fixes:

* Pinching now zooms around the point between the fingers instead of throwing the child to one side.
* The child no longer drifts when pinching past `minScale` or `maxScale`.
* `resetOnRelease` now waits until all fingers are lifted.
* Replaced deprecated `Matrix4` calls.
* The minimum Flutter version now matches the required Dart SDK.

## 0.0.1

* Initial release.
* `PinchZoomAny` widget with pinch-to-zoom, pan, double-tap zoom, and double-tap reset.
* Configurable `minScale`, `maxScale`, `doubleTapScale`, `resetOnRelease`, and `clipBehavior`.
* `onScaleChanged` callback for reacting to scale changes.
* Zero external dependencies — pure Flutter.
