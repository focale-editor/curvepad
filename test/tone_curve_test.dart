import 'dart:typed_data';

import 'package:curvepad/curvepad.dart';
import 'package:flutter_test/flutter_test.dart';

/// Exercises tone-curve normalization, interpolation and JSON.
void main() {
  group('construction', () {
    test('the identity curve maps every value to itself', () {
      for (final double x in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        expect(ToneCurve.identity.evaluate(x), closeTo(x, 1e-9));
      }
      expect(ToneCurve.identity.isIdentity, isTrue);
    });

    test('points are sorted by x', () {
      final ToneCurve curve = ToneCurve(const [ToneCurvePoint(0.8, 0.2), ToneCurvePoint(0.2, 0.8)]);
      expect(curve.points.map((point) => point.x), [0, 0.2, 0.8, 1]);
    });

    test('missing endpoints are added', () {
      final ToneCurve curve = ToneCurve(const [ToneCurvePoint(0.5, 0.5)]);
      expect(curve.points.first.x, 0);
      expect(curve.points.last.x, 1);
    });

    test('points are clamped to the unit square', () {
      final ToneCurve curve = ToneCurve(const [ToneCurvePoint(-1, 5), ToneCurvePoint(2, -3)]);
      for (final ToneCurvePoint point in curve.points) {
        expect(point.x, inInclusiveRange(0, 1));
        expect(point.y, inInclusiveRange(0, 1));
      }
    });

    test('two points at the same x collapse into one', () {
      final ToneCurve curve = ToneCurve(const [
        ToneCurvePoint(0, 0),
        ToneCurvePoint(0.5, 0.2),
        ToneCurvePoint(0.5, 0.9),
        ToneCurvePoint(1, 1),
      ]);

      expect(curve.points.where((point) => point.x == 0.5), hasLength(1));
      expect(curve.points.firstWhere((point) => point.x == 0.5).y, 0.9, reason: 'the later point wins');
    });

    test('an empty point list falls back to the identity', () {
      expect(ToneCurve(const []), ToneCurve.identity);
    });
  });

  group('evaluation', () {
    test('passes through its control points', () {
      final ToneCurve curve = ToneCurve(const [ToneCurvePoint(0, 0), ToneCurvePoint(0.3, 0.6), ToneCurvePoint(1, 1)]);

      expect(curve.evaluate(0), closeTo(0, 1e-9));
      expect(curve.evaluate(0.3), closeTo(0.6, 1e-9));
      expect(curve.evaluate(1), closeTo(1, 1e-9));
    });

    test('stays inside 0..1 even for aggressive curves', () {
      final ToneCurve curve = ToneCurve(const [
        ToneCurvePoint(0, 0),
        ToneCurvePoint(0.1, 0.95),
        ToneCurvePoint(0.9, 0.05),
        ToneCurvePoint(1, 1),
      ]);

      for (int step = 0; step <= 100; step++) {
        expect(curve.evaluate(step / 100), inInclusiveRange(0, 1));
      }
    });

    test('never overshoots between increasing points', () {
      // Monotone interpolation is the whole reason for Fritsch-Carlson tangents:
      // a curve through rising points must not dip on the way.
      final ToneCurve curve = ToneCurve(const [
        ToneCurvePoint(0, 0),
        ToneCurvePoint(0.2, 0.05),
        ToneCurvePoint(0.8, 0.95),
        ToneCurvePoint(1, 1),
      ]);

      double previous = -1;
      for (int step = 0; step <= 200; step++) {
        final double value = curve.evaluate(step / 200);
        expect(value, greaterThanOrEqualTo(previous - 1e-9), reason: 'the curve dipped at ${step / 200}');
        previous = value;
      }
    });

    test('a flat segment stays flat', () {
      final ToneCurve curve = ToneCurve(const [ToneCurvePoint(0, 0.5), ToneCurvePoint(0.5, 0.5), ToneCurvePoint(1, 0.5)]);

      expect(curve.evaluate(0.25), closeTo(0.5, 1e-9));
      expect(curve.evaluate(0.75), closeTo(0.5, 1e-9));
    });

    test('inputs outside 0..1 are clamped', () {
      expect(ToneCurve.identity.evaluate(-5), 0);
      expect(ToneCurve.identity.evaluate(5), 1);
    });

    test('evaluation is deterministic', () {
      final ToneCurve curve = ToneCurve(const [ToneCurvePoint(0, 0), ToneCurvePoint(0.42, 0.71), ToneCurvePoint(1, 1)]);

      expect(curve.evaluate(0.33), curve.evaluate(0.33));
    });
  });

  group('editing', () {
    test('adding a point keeps the curve sorted', () {
      final ToneCurve curve = ToneCurve.identity.withPoint(const ToneCurvePoint(0.4, 0.7));
      expect(curve.points, hasLength(3));
      expect(curve.points[1], const ToneCurvePoint(0.4, 0.7));
    });

    test('a removed interior point disappears', () {
      final ToneCurve curve = ToneCurve.identity.withPoint(const ToneCurvePoint(0.4, 0.7)).withoutPointAt(1);
      expect(curve, ToneCurve.identity);
    });

    test('endpoints cannot be removed', () {
      expect(ToneCurve.identity.withoutPointAt(0), ToneCurve.identity);
      expect(ToneCurve.identity.withoutPointAt(1), ToneCurve.identity);
    });

    test('an endpoint may only move vertically', () {
      final ToneCurve curve = ToneCurve.identity.withMovedPoint(0, const ToneCurvePoint(0.5, 0.3));
      expect(curve.points.first.x, 0, reason: 'the curve must keep covering 0..1');
      expect(curve.points.first.y, 0.3);
    });

    test('an interior point moves freely', () {
      final ToneCurve curve = ToneCurve.identity.withPoint(const ToneCurvePoint(0.4, 0.4)).withMovedPoint(1, const ToneCurvePoint(0.6, 0.2));

      expect(curve.points[1], const ToneCurvePoint(0.6, 0.2));
    });

    test('moving an unknown index is a no-op', () {
      expect(ToneCurve.identity.withMovedPoint(9, const ToneCurvePoint(0.5, 0.5)), ToneCurve.identity);
    });
  });

  group('lookup table', () {
    test('has one entry per 8-bit level', () {
      expect(ToneCurve.identity.toLut(), hasLength(256));
    });

    test('the identity table is the ramp', () {
      final Float32List lut = ToneCurve.identity.toLut();
      expect(lut.first, closeTo(0, 1e-6));
      expect(lut.last, closeTo(1, 1e-6));
      expect(lut[128], closeTo(128 / 255, 1e-6));
    });
  });

  group('serialization', () {
    test('survives a round trip', () {
      final ToneCurve curve = ToneCurve(const [ToneCurvePoint(0, 0.1), ToneCurvePoint(0.35, 0.62), ToneCurvePoint(1, 0.9)]);

      expect(ToneCurve.fromJson(curve.toJson()), curve);
    });

    test('falls back to the identity on malformed data', () {
      expect(ToneCurve.fromJson(null), ToneCurve.identity);
      expect(ToneCurve.fromJson('nope'), ToneCurve.identity);
      expect(ToneCurve.fromJson(const [0, 1, 2]), ToneCurve.identity, reason: 'odd length');
      expect(ToneCurve.fromJson(const [0, 1, double.nan, 1]), ToneCurve.identity);
    });
  });

  test('a point with no room between its neighbours still moves vertically', () {
    // Neighbours closer than the editor's minimum gap can only come from a
    // file. Clamping between them used to throw, in the middle of a drag.
    final ToneCurve curve = ToneCurve.fromJson(const [0.0, 0.5, 0.50005, 0.5001, 1.0, 0.0, 0.3, 0.4, 0.6, 1.0]);

    final ToneCurve moved = curve.withMovedPoint(2, const ToneCurvePoint(0.7, 0.9));

    expect(moved.points[2], const ToneCurvePoint(0.50005, 0.9));
    expect(moved.points.map((point) => point.x), [0.0, 0.5, 0.50005, 0.5001, 1.0]);
  });

  test('non-finite points are dropped instead of corrupting the order', () {
    final ToneCurve curve = ToneCurve(const [ToneCurvePoint(double.nan, 0.5), ToneCurvePoint(0.5, double.infinity), ToneCurvePoint(0.25, 0.75)]);
    expect(curve.points, const [ToneCurvePoint(0, 0.75), ToneCurvePoint(0.25, 0.75), ToneCurvePoint(1, 0.75)]);
  });
}
