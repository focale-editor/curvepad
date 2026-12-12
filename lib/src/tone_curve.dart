import 'dart:math' as math;
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// A control point of a tone curve, in normalized 0..1 coordinates.
@immutable
final class ToneCurvePoint with Equatable {
  /// Horizontal coordinate in this curve point's coordinate space.
  final double x;

  /// Vertical coordinate in this curve point's coordinate space.
  final double y;

  /// Creates a curve point.
  const ToneCurvePoint(this.x, this.y);

  @override
  List<Object?> get props => [x, y];
}

/// A tone curve mapping input intensity to output intensity.
///
/// Points are always sorted by x and always include both endpoints, so a curve
/// is total over 0..1 and never has to guess what happens outside its data.
@immutable
final class ToneCurve with Equatable {
  /// The identity curve: output equals input.
  static const ToneCurve identity = ToneCurve._([ToneCurvePoint(0, 0), ToneCurvePoint(1, 1)]);

  /// Number of entries in the lookup table this curve compiles to.
  static const int lutSize = 256;

  /// Control points sorted by input value.
  final List<ToneCurvePoint> points;

  /// Builds a curve from arbitrary points.
  ///
  /// Non-finite points are dropped. The rest are clamped to the unit square,
  /// sorted by x, de-duplicated on x — two points at the same x would make the
  /// curve ambiguous — and completed with endpoints when missing.
  factory ToneCurve(Iterable<ToneCurvePoint> points) {
    final List<ToneCurvePoint> cleaned = [];
    final List<ToneCurvePoint> sorted = [
      for (final ToneCurvePoint point in points)
        if (point.x.isFinite && point.y.isFinite) ToneCurvePoint(point.x.clamp(0.0, 1.0), point.y.clamp(0.0, 1.0)),
    ]..sort((first, second) => first.x.compareTo(second.x));

    for (final ToneCurvePoint point in sorted) {
      if (cleaned.isNotEmpty && (point.x - cleaned.last.x).abs() < 1e-6) {
        cleaned[cleaned.length - 1] = point;
      } else {
        cleaned.add(point);
      }
    }

    if (cleaned.isEmpty) {
      return identity;
    }
    if (cleaned.first.x > 0) {
      cleaned.insert(0, ToneCurvePoint(0, cleaned.first.y));
    }
    if (cleaned.last.x < 1) {
      cleaned.add(ToneCurvePoint(1, cleaned.last.y));
    }
    return ToneCurve._(List.unmodifiable(cleaned));
  }

  /// Wraps points that are already normalized.
  const ToneCurve._(this.points);

  /// Reads a curve written by [toJson], falling back to [identity].
  factory ToneCurve.fromJson(Object? json) {
    if (json is! List || json.length < 4 || json.length.isOdd) {
      return identity;
    }
    final int half = json.length ~/ 2;
    final List<ToneCurvePoint> points = [];
    for (int index = 0; index < half; index++) {
      final Object? x = json[index];
      final Object? y = json[half + index];
      if (x is! num || y is! num || !x.isFinite || !y.isFinite) {
        return identity;
      }
      points.add(ToneCurvePoint(x.toDouble(), y.toDouble()));
    }
    return ToneCurve(points);
  }

  /// Whether this curve leaves every value untouched.
  bool get isIdentity => points.length == 2 && points.first == const ToneCurvePoint(0, 0) && points.last == const ToneCurvePoint(1, 1);

  /// Returns this curve with [point] added or moved.
  ToneCurve withPoint(ToneCurvePoint point) => ToneCurve([...points, point]);

  /// Returns this curve with the point at [index] removed.
  ///
  /// Endpoints are kept: a curve without them would be undefined at 0 or 1.
  ToneCurve withoutPointAt(int index) {
    if (index <= 0 || index >= points.length - 1) {
      return this;
    }
    return ToneCurve([...points]..removeAt(index));
  }

  /// Returns this curve with the point at [index] moved to [point].
  ///
  /// Endpoints may only move vertically, so the curve keeps covering 0..1. So
  /// does a point squeezed between neighbours closer than the minimum gap —
  /// possible in a curve read from a file — which has no room to move sideways.
  ToneCurve withMovedPoint(int index, ToneCurvePoint point) {
    if (index < 0 || index >= points.length) {
      return this;
    }
    final List<ToneCurvePoint> updated = [...points];
    final bool isEndpoint = index == 0 || index == points.length - 1;
    final double lower = isEndpoint ? 0 : points[index - 1].x + 1e-4;
    final double upper = isEndpoint ? 0 : points[index + 1].x - 1e-4;
    final double x = isEndpoint || lower > upper ? points[index].x : point.x.clamp(lower, upper);
    updated[index] = ToneCurvePoint(x, point.y);
    return ToneCurve(updated);
  }

  /// Evaluates the curve at [x], using monotone cubic interpolation.
  ///
  /// Fritsch–Carlson tangents are used rather than plain Catmull-Rom because
  /// they cannot overshoot: a curve drawn through increasing points never dips,
  /// which would show up as banding or inverted tones in the image.
  double evaluate(double x) => _evaluate(x, points.length < 2 ? const [] : _tangents());

  /// Compiles the cubic segments once, retaining all authored control points.
  ///
  /// Extended evaluation continues the endpoint tangents outside the unit range.
  double Function(double) compile({bool extended = false}) {
    final List<double> tangents = _tangents();
    return (value) {
      if (extended && value < 0) {
        return points.first.y + value * tangents.first;
      }
      if (extended && value > 1) {
        return points.last.y + (value - 1) * tangents.last;
      }
      return _evaluate(value, tangents);
    };
  }

  /// Evaluates at [x] with the curve's [tangents] already computed.
  double _evaluate(double x, List<double> tangents) {
    final double clamped = x.clamp(0.0, 1.0);
    if (points.length < 2) {
      return clamped;
    }

    int index = 0;
    while (index < points.length - 2 && points[index + 1].x < clamped) {
      index++;
    }

    final ToneCurvePoint p0 = points[index];
    final ToneCurvePoint p1 = points[index + 1];
    final double span = p1.x - p0.x;
    if (span <= 1e-9) {
      return p1.y.clamp(0.0, 1.0);
    }

    final double t = (clamped - p0.x) / span;
    final double t2 = t * t;
    final double t3 = t2 * t;

    final double h00 = 2 * t3 - 3 * t2 + 1;
    final double h10 = t3 - 2 * t2 + t;
    final double h01 = -2 * t3 + 3 * t2;
    final double h11 = t3 - t2;

    final double value = h00 * p0.y + h10 * span * tangents[index] + h01 * p1.y + h11 * span * tangents[index + 1];
    return value.clamp(0.0, 1.0);
  }

  /// Compiles this curve to a 256-entry lookup table.
  ///
  /// The tangents depend only on the points, so they are computed once here
  /// rather than once for each of the 256 entries.
  Float32List toLut() {
    final Float32List lut = Float32List(lutSize);
    final List<double> tangents = points.length < 2 ? const [] : _tangents();
    for (int index = 0; index < lutSize; index++) {
      lut[index] = _evaluate(index / (lutSize - 1), tangents);
    }
    return lut;
  }

  /// Computes monotone cubic tangents at each control point.
  List<double> _tangents() {
    final int count = points.length;
    final List<double> slopes = List.filled(count - 1, 0);
    for (int index = 0; index < count - 1; index++) {
      final double dx = points[index + 1].x - points[index].x;
      slopes[index] = dx <= 1e-9 ? 0 : (points[index + 1].y - points[index].y) / dx;
    }

    final List<double> tangents = List.filled(count, 0);
    tangents[0] = slopes.first;
    tangents[count - 1] = slopes.last;
    for (int index = 1; index < count - 1; index++) {
      // A sign change means a local extremum; a zero tangent there is what keeps
      // the interpolation monotone between the surrounding points.
      tangents[index] = slopes[index - 1] * slopes[index] <= 0 ? 0 : (slopes[index - 1] + slopes[index]) / 2;
    }

    for (int index = 0; index < count - 1; index++) {
      if (slopes[index] == 0) {
        tangents[index] = 0;
        tangents[index + 1] = 0;
        continue;
      }
      final double alpha = tangents[index] / slopes[index];
      final double beta = tangents[index + 1] / slopes[index];
      final double magnitude = alpha * alpha + beta * beta;
      if (magnitude > 9) {
        final double scale = 3 / math.sqrt(magnitude);
        tangents[index] = scale * alpha * slopes[index];
        tangents[index + 1] = scale * beta * slopes[index];
      }
    }

    return tangents;
  }

  /// Serializes this tone curve to JSON-compatible values.
  List<Object?> toJson() => [for (final ToneCurvePoint point in points) point.x, for (final ToneCurvePoint point in points) point.y];

  @override
  List<Object?> get props => [points];
}

/// Identifies one editable channel in a curves adjustment.
enum ToneCurveChannel {
  /// Applies before the three colour channels split.
  rgb,

  /// Applies to the red channel after the RGB curve.
  red,

  /// Applies to the green channel after the RGB curve.
  green,

  /// Applies to the blue channel after the RGB curve.
  blue,

  /// Applies to each CMYK ink before its individual curve.
  cmyk,

  /// Applies only to cyan ink.
  cyan,

  /// Applies only to magenta ink.
  magenta,

  /// Applies only to yellow ink.
  yellow,

  /// Applies only to black ink.
  black,
}

/// The master and per-channel curves of one curves adjustment.
@immutable
final class ToneCurves with Equatable {
  /// Identity curves for every RGB and CMYK channel.
  static const ToneCurves identity = ToneCurves();

  /// Curve applied to every channel first.
  final ToneCurve rgb;

  /// Curve applied to red after [rgb].
  final ToneCurve red;

  /// Curve applied to green after [rgb].
  final ToneCurve green;

  /// Curve applied to blue after [rgb].
  final ToneCurve blue;

  /// Master curve for CMYK ink coverage, independent of the RGB master.
  final ToneCurve cmyk;

  /// Individual cyan ink curve.
  final ToneCurve cyan;

  /// Individual magenta ink curve.
  final ToneCurve magenta;

  /// Individual yellow ink curve.
  final ToneCurve yellow;

  /// Individual black ink curve.
  final ToneCurve black;

  /// Creates a complete curves set.
  const ToneCurves({
    this.rgb = ToneCurve.identity,
    this.red = ToneCurve.identity,
    this.green = ToneCurve.identity,
    this.blue = ToneCurve.identity,
    this.cmyk = ToneCurve.identity,
    this.cyan = ToneCurve.identity,
    this.magenta = ToneCurve.identity,
    this.yellow = ToneCurve.identity,
    this.black = ToneCurve.identity,
  });

  /// Whether every RGB and CMYK curve leaves its channel unchanged.
  bool get isIdentity => isRgbIdentity && !hasInkCurves;

  /// Whether the RGB master and channel curves leave colour unchanged.
  bool get isRgbIdentity => rgb.isIdentity && red.isIdentity && green.isIdentity && blue.isIdentity;

  /// Whether any CMYK ink curve changes its component.
  bool get hasInkCurves => !cmyk.isIdentity || !cyan.isIdentity || !magenta.isIdentity || !yellow.isIdentity || !black.isIdentity;

  /// Returns the curve assigned to [channel].
  ToneCurve curveFor(ToneCurveChannel channel) => switch (channel) {
    .rgb => rgb,
    .red => red,
    .green => green,
    .blue => blue,
    .cmyk => cmyk,
    .cyan => cyan,
    .magenta => magenta,
    .yellow => yellow,
    .black => black,
  };

  /// Returns this set with [channel] replaced by [curve].
  ToneCurves withCurve(ToneCurveChannel channel, ToneCurve curve) => ToneCurves(
    rgb: channel == ToneCurveChannel.rgb ? curve : rgb,
    red: channel == ToneCurveChannel.red ? curve : red,
    green: channel == ToneCurveChannel.green ? curve : green,
    blue: channel == ToneCurveChannel.blue ? curve : blue,
    cmyk: channel == ToneCurveChannel.cmyk ? curve : cmyk,
    cyan: channel == ToneCurveChannel.cyan ? curve : cyan,
    magenta: channel == ToneCurveChannel.magenta ? curve : magenta,
    yellow: channel == ToneCurveChannel.yellow ? curve : yellow,
    black: channel == ToneCurveChannel.black ? curve : black,
  );

  @override
  List<Object?> get props => [rgb, red, green, blue, cmyk, cyan, magenta, yellow, black];
}
