import 'dart:math' as math;

import 'calculator.dart';

class Stats {
  Stats._({
    required this.n,
    required this.sum,
    required this.mean,
    required this.median,
    required this.min,
    required this.max,
    required this.q1,
    required this.q3,
    required this.variance,
    required this.popVariance,
    required this.modes,
  });

  final int n;
  final double sum, mean, median, min, max, q1, q3;

  /// Sample variance (n-1). NaN when n == 1.
  final double variance;
  final double popVariance;
  final List<double> modes;

  double get stdev => math.sqrt(variance);
  double get popStdev => math.sqrt(popVariance);
  double get range => max - min;
  double get iqr => q3 - q1;

  factory Stats.of(List<double> data) {
    if (data.isEmpty) throw const FormatException('Enter some numbers');
    final v = [...data]..sort();
    final n = v.length;
    final sum = v.fold<double>(0, (a, b) => a + b);
    final mean = sum / n;
    var ss = 0.0;
    for (final x in v) {
      ss += (x - mean) * (x - mean);
    }
    final counts = <double, int>{};
    for (final x in v) {
      final k = double.parse(x.toStringAsPrecision(12));
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final top = counts.values.fold<int>(0, (a, b) => a > b ? a : b);
    return Stats._(
      n: n,
      sum: sum,
      mean: mean,
      median: _median(v),
      min: v.first,
      max: v.last,
      // Median of the lower / upper half (the middle value is left out).
      q1: n < 2 ? v.first : _median(v.sublist(0, n ~/ 2)),
      q3: n < 2 ? v.first : _median(v.sublist((n + 1) ~/ 2)),
      variance: n > 1 ? ss / (n - 1) : double.nan,
      popVariance: ss / n,
      modes: top > 1
          ? [for (final e in counts.entries) if (e.value == top) e.key]
          : const [],
    );
  }

  static double _median(List<double> s) {
    final m = s.length ~/ 2;
    return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
  }
}

class LinearFit {
  const LinearFit(this.slope, this.intercept, this.r);
  final double slope, intercept, r;
  double get r2 => r * r;
}

/// Least-squares line y = slope·x + intercept.
LinearFit linearFit(List<double> x, List<double> y) {
  if (x.length != y.length) {
    throw FormatException(
        'X and Y need the same number of values (${x.length} vs ${y.length})');
  }
  if (x.length < 2) throw const FormatException('Need at least 2 points');
  final n = x.length;
  final mx = x.reduce((a, b) => a + b) / n;
  final my = y.reduce((a, b) => a + b) / n;
  var sxx = 0.0, syy = 0.0, sxy = 0.0;
  for (var i = 0; i < n; i++) {
    sxx += (x[i] - mx) * (x[i] - mx);
    syy += (y[i] - my) * (y[i] - my);
    sxy += (x[i] - mx) * (y[i] - my);
  }
  if (sxx == 0) throw const FormatException('All X values are equal');
  final slope = sxy / sxx;
  return LinearFit(
    slope,
    my - slope * mx,
    syy == 0 ? double.nan : sxy / math.sqrt(sxx * syy),
  );
}

/// Numbers separated by commas, semicolons, new lines or spaces.
/// Each entry may be an expression: 4.7k, 2×π, sqrt(2) ...
List<double> parseNumberList(String text,
    {Map<String, double> vars = const {}}) {
  final out = <double>[];
  for (final raw in text.split(RegExp(r'[,;\n]+'))) {
    final t = raw.trim();
    if (t.isEmpty) continue;
    final parts = t.split(RegExp(r'\s+'));
    if (parts.length > 1) {
      final vals = <double>[];
      var ok = true;
      for (final p in parts) {
        try {
          vals.add(Calculator.evaluate(p, vars: vars));
        } on FormatException {
          ok = false;
          break;
        }
      }
      if (ok) {
        out.addAll(vals);
        continue;
      }
    }
    out.add(Calculator.evaluate(t, vars: vars));
  }
  return out;
}