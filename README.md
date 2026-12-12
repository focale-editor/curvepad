<p align="center">
  <img src="screenshots/overview.png" alt="CurvePad package illustration" width="180">
</p>

# CurvePad

CurvePad edits a tone curve in Flutter. Start with `CurveEditor` for monotone cubic interpolation, or supply your own evaluation and editing callbacks to `PointCurveEditor`.

![An S curve with four control points, tonal scales and numeric levels.](screenshots/example.png)

## Supported features

- Pointer insertion, dragging and secondary-click removal with fixed endpoint inputs.
- A keyboard-accessible point selector and numeric input and output coordinates.
- Monotone cubic interpolation, immutable updates and 256-entry floating lookup tables.
- Optional tonal axes, a reference diagonal, custom accents and localized control labels.

## Getting started

```sh
flutter pub add curvepad material_ui
```

```dart
import 'package:curvepad/curvepad.dart';
import 'package:material_ui/material_ui.dart';
```

In a stateful widget, place the following members in the `State` class. The example uses a `MaterialApp` and a `Scaffold`.

```dart
ToneCurve curve = ToneCurve.identity;

@override
Widget build(BuildContext context) => CurveEditor(
  value: curve,
  onChanged: (next) => setState(() => curve = next),
  onChangeEnd: () => debugPrint('Curve edit finished'),
);
```

See the [usage guide](docs/usage.md) for details and limits.

## Example

Run the [example](example/lib/main.dart) from a local checkout.

```sh
cd example
flutter pub get
flutter run -d linux
```

See the [contributing guidelines](CONTRIBUTING.md) for development setup and checks.

---

Built for **[Focale](https://focale-editor.app)**, an advanced local image editor. Discover what these packages make possible in a real creative workflow.
