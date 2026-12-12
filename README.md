<p align="center">
  <img src="screenshots/overview.png" alt="CurvePad package illustration" width="180">
</p>

# CurvePad

CurvePad is a tone curve editor for Flutter, like the Curves adjustment of photo editors. Users click the graph to add points, drag them to reshape the curve and type exact input and output levels.

`CurveEditor` edits the `ToneCurve` model, which interpolates with monotone cubic splines and can be sampled into a lookup table for your renderer. If your application has its own curve model, `PointCurveEditor` offers the same interface, driven by your callbacks.

![An S curve with four control points, tonal scales and numeric levels.](screenshots/example.png)

## Supported features

- Points added by clicking, moved by dragging and removed with a secondary click. Endpoints only move vertically.
- A keyboard-accessible point selector and numeric fields for precise input and output levels.
- Monotone cubic interpolation, which never overshoots between points, and 256-entry floating-point lookup tables.
- Optional tonal axes, a reference diagonal, custom accent colors and localized labels.

## Installation

Add CurvePad to a Flutter project, together with `material_ui`, which provides the widgets used below:

```sh
flutter pub add curvepad material_ui
```

## Usage

Keep the curve in a `State` object and pass the updated value back from `onChanged`:

```dart
import 'package:curvepad/curvepad.dart';
import 'package:material_ui/material_ui.dart';

ToneCurve curve = ToneCurve.identity;

@override
Widget build(BuildContext context) => CurveEditor(
  value: curve,
  onChanged: (next) => setState(() => curve = next),
  onChangeEnd: () => debugPrint('Curve edit finished'),
);
```

`onChanged` fires during a drag, for live previews. `onChangeEnd` fires once at the end of a gesture or a typed edit, which is the right place to record an undo step. Call `curve.toLut()` to get 256 samples for your pixel pipeline.

## More documentation

- [Usage guide](docs/usage.md): coordinates, editing gestures, custom curve models and sampling.
- [API reference](https://pub.dev/documentation/curvepad/latest/)

## Example and development

The [example](example/lib/main.dart) edits an S curve and can reset it. Run it from a local checkout:

```sh
cd example
flutter pub get
flutter run -d linux
```

See the [contributing guidelines](CONTRIBUTING.md) for development setup and checks.

---

Built for **[Focale](https://focale-editor.app)**, an advanced local image editor. Discover what these packages make possible in a real creative workflow.
