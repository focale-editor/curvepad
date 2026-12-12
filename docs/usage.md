# Using CurvePad

## Coordinates and editing

The model uses normalized coordinates from 0 to 1. The input fields map these to levels 0 through 255 and apply on Enter or when they lose focus. Higher output values appear nearer the top. Click empty graph space to insert a point and continue dragging it. The plus command inserts a point halfway through the selected segment. Endpoints move vertically.

For a custom curve, keep the supplied `PointCurveHandle` list sorted by X, include both endpoints and return the new index from `onAdd`. Return null to reject insertion. The owner validates its own constraints and publishes updated points. A corner handle is drawn as a square.

## Sampling

`ToneCurve.compile()` computes tangents once and returns a function for repeated evaluations. `toLut()` samples all 256 input levels into a Float32List. `ToneCurves` stores separate RGB and CMYK channels. The host chooses how to apply the curves to pixels. Serialize individual curves with `toJson` and restore with `ToneCurve.fromJson`.

Use `CurveLabels` for localized captions. Persist a gesture at `onChangeEnd`, after applying the last `onChanged` callback.
