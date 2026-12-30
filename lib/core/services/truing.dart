// Truing: find the muzzle velocity or ballistic-coefficient value that makes
// the predicted elevation hold at a known range equal the hold that was
// actually needed there.
//
// This file is solver-agnostic on purpose: the caller passes a function that
// returns the predicted hold for a candidate value, so the search can be
// tested without the native engine.

/// Why a truing search ended without a value.
enum TruingFailure {
  /// The observed hold is outside what the allowed range of values can
  /// produce (the bounds do not bracket the answer).
  outOfBounds,

  /// The predicted hold could not be computed for a candidate value.
  predictionFailed,
}

class TruingResult {
  /// The trued value, or null when the search failed.
  final double? value;

  /// Predicted hold minus observed hold at [value], in the unit the caller's
  /// function returns. Null when the search failed.
  final double? residual;

  /// How many times the prediction function was called.
  final int evaluations;

  final TruingFailure? failure;

  const TruingResult.success({
    required double this.value,
    required double this.residual,
    required this.evaluations,
  }) : failure = null;

  const TruingResult.failed(TruingFailure this.failure, this.evaluations)
    : value = null,
      residual = null;

  bool get isSuccess => failure == null;
}

/// Finds `x` in `[lo, hi]` for which `predictHold(x)` equals [observedHold].
///
/// [predictHold] must be monotonic over `[lo, hi]` (the hold needed at a
/// fixed range falls steadily as muzzle velocity or BC rises, so this holds
/// for truing). It may return NaN or throw when the engine cannot solve a
/// candidate; that ends the search with [TruingFailure.predictionFailed].
///
/// The search is plain bisection: it needs no derivative, cannot leave the
/// bounds, and always halves the interval, which matters more here than
/// speed. It stops when the interval is narrower than [valueTolerance] or
/// the hold error is below [holdTolerance].
TruingResult solveTruing({
  required double Function(double value) predictHold,
  required double observedHold,
  required double lo,
  required double hi,
  double valueTolerance = 1e-3,
  double holdTolerance = 1e-7,
  int maxIterations = 60,
}) {
  assert(lo < hi, 'lo must be below hi');
  var evaluations = 0;

  double? errorAt(double x) {
    evaluations++;
    try {
      final hold = predictHold(x);
      if (hold.isNaN || hold.isInfinite) return null;
      return hold - observedHold;
    } catch (_) {
      return null;
    }
  }

  var a = lo;
  var b = hi;
  final errA = errorAt(a);
  final errB = errorAt(b);
  if (errA == null || errB == null) {
    return TruingResult.failed(TruingFailure.predictionFailed, evaluations);
  }
  if (errA == 0) {
    return TruingResult.success(value: a, residual: 0, evaluations: evaluations);
  }
  if (errB == 0) {
    return TruingResult.success(value: b, residual: 0, evaluations: evaluations);
  }
  if (errA.sign == errB.sign) {
    return TruingResult.failed(TruingFailure.outOfBounds, evaluations);
  }

  final signA = errA.sign;
  var mid = (a + b) / 2;
  var errMid = 0.0;
  for (var i = 0; i < maxIterations; i++) {
    mid = (a + b) / 2;
    final e = errorAt(mid);
    if (e == null) {
      return TruingResult.failed(TruingFailure.predictionFailed, evaluations);
    }
    errMid = e;
    if (errMid.abs() <= holdTolerance || (b - a) / 2 <= valueTolerance) {
      break;
    }
    if (errMid.sign == signA) {
      a = mid;
    } else {
      b = mid;
    }
  }
  return TruingResult.success(
    value: mid,
    residual: errMid,
    evaluations: evaluations,
  );
}
