// Unit tests for the truing search. No native engine needed: the predicted
// hold comes from the closed-form flat-fire, no-drag model
//   hold(v) = g * R / (2 * v^2)   [radians, small angle]
// which is monotonic in v like the real thing.

import 'package:test/test.dart';
import 'package:ebalistyka/core/services/truing.dart';

const _g = 9.80665;
const _rangeM = 800.0;

double _vacuumHold(double v) => _g * _rangeM / (2 * v * v);

void main() {
  group('solveTruing', () {
    test('recovers the velocity that produced the observed hold', () {
      const trueV = 812.0;
      final result = solveTruing(
        predictHold: _vacuumHold,
        observedHold: _vacuumHold(trueV),
        lo: 600,
        hi: 1000,
      );
      expect(result.isSuccess, isTrue);
      expect(result.value, closeTo(trueV, 0.01));
      expect(result.residual!.abs(), lessThan(1e-6));
    });

    test('returns a bound exactly when the answer sits on it', () {
      final result = solveTruing(
        predictHold: _vacuumHold,
        observedHold: _vacuumHold(600),
        lo: 600,
        hi: 1000,
      );
      expect(result.isSuccess, isTrue);
      expect(result.value, 600);
      expect(result.evaluations, 2);
    });

    test('fails with outOfBounds when the bounds do not bracket', () {
      final result = solveTruing(
        predictHold: _vacuumHold,
        observedHold: _vacuumHold(500), // needs a velocity below lo
        lo: 600,
        hi: 1000,
      );
      expect(result.isSuccess, isFalse);
      expect(result.failure, TruingFailure.outOfBounds);
      expect(result.value, isNull);
    });

    test('fails with predictionFailed when the engine returns NaN', () {
      final result = solveTruing(
        predictHold: (v) => v > 790 && v < 810 ? double.nan : _vacuumHold(v),
        observedHold: _vacuumHold(800),
        lo: 600,
        hi: 1000,
      );
      expect(result.failure, TruingFailure.predictionFailed);
    });

    test('fails with predictionFailed when the engine throws', () {
      final result = solveTruing(
        predictHold: (v) => throw StateError('no solution'),
        observedHold: 0.001,
        lo: 600,
        hi: 1000,
      );
      expect(result.failure, TruingFailure.predictionFailed);
    });

    test('works for a rising function too (sign of slope does not matter)', () {
      final result = solveTruing(
        predictHold: (x) => 3 * x - 1,
        observedHold: 5,
        lo: 0,
        hi: 10,
        valueTolerance: 1e-9,
      );
      expect(result.value, closeTo(2, 1e-6));
    });

    test('stays within the iteration budget', () {
      final result = solveTruing(
        predictHold: _vacuumHold,
        observedHold: _vacuumHold(777.7),
        lo: 100,
        hi: 2000,
        valueTolerance: 0,
        holdTolerance: 0,
        maxIterations: 20,
      );
      expect(result.isSuccess, isTrue);
      expect(result.evaluations, 22); // two bounds + 20 midpoints
    });
  });
}
