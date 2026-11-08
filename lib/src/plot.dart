part of '../calculator.dart';

enum PointKind { root, min, max, yIntercept, intersection }

class PlotPoint {
  const PlotPoint(this.x, this.y, this.kind, {this.curve = 0, this.other});

  final double x;
  final double y;
  final PointKind kind;

  /// Which function this point belongs to (0 = f1).
  final int curve;

  /// For intersections: the second function.
  final int? other;
}

/// A function of x, ready for plotting and analysis.
class FunctionPlot {
  FunctionPlot(String expression,
      {this.degrees = false, this.vars = const {}, this.index = 0})
      : _src = Calculator._normalize(expression.replaceAll('X', 'x'));

  final String _src;
  final bool degrees;
  final Map<String, double> vars;
  final int index;
  FormatException? lastError;

  /// f(x), or NaN where the function is undefined.
  double at(double x) {
    try {
      return _Parser(_src, degrees, {...vars, 'x': x}).parse();
    } on FormatException catch (e) {
      lastError = e;
      return double.nan;
    }
  }

  /// Null if at least one sample in the range is defined, otherwise a message.
  String? problem(double xMin, double xMax) {
    lastError = null;
    for (var i = 0; i <= 40; i++) {
      if (at(xMin + (xMax - xMin) * i / 40).isFinite) return null;
    }
    return lastError?.message ?? 'Nothing to plot here';
  }

  /// Roots, local maxima/minima and the y-intercept inside [xMin, xMax].
  List<PlotPoint> specialPoints(double xMin, double xMax, {int steps = 1200}) {
    final h = (xMax - xMin) / steps;
    final xs = [for (var i = 0; i <= steps; i++) xMin + i * h];
    final ys = [for (final x in xs) at(x)];
    final roots = <PlotPoint>[];
    final extrema = <PlotPoint>[];

    // Roots where the sign changes (bisection).
    for (var i = 0; i < steps; i++) {
      final ya = ys[i], yb = ys[i + 1];
      if (ya.isNaN) continue;
      if (ya == 0) {
        if (i == 0 || ys[i - 1] != 0) {
          roots.add(PlotPoint(xs[i], 0, PointKind.root, curve: index));
        }
      } else if (!yb.isNaN && ya.sign * yb.sign < 0) {
        final r = Calculator._bisect(at, xs[i], xs[i + 1]);
        // A real root is far smaller than the samples; a pole (1/x) is not.
        if (at(r).abs() <= math.min(ya.abs(), yb.abs())) {
          roots.add(PlotPoint(r, 0, PointKind.root, curve: index));
        }
      }
    }
    if (ys.last == 0 && ys[steps - 1] != 0) {
      roots.add(PlotPoint(xs.last, 0, PointKind.root, curve: index));
    }

    // Local extrema.
    for (var i = 1; i < steps; i++) {
      final a = ys[i - 1], b = ys[i], c = ys[i + 1];
      if (a.isNaN || b.isNaN || c.isNaN) continue;
      final isMax = b > a && b >= c;
      final isMin = b < a && b <= c;
      if (!isMax && !isMin) continue;
      final gap = math.max((b - a).abs(), (b - c).abs());
      if (gap < 1e-12 * (1 + b.abs())) continue; // floating point noise
      final x = _refine(xs[i - 1], xs[i + 1], isMax);
      final y = at(x);
      if (y.isNaN || (y - b).abs() > gap + 1e-12) continue; // a pole
      if (y.abs() < 1e-9) {
        roots.add(PlotPoint(x, 0, PointKind.root, curve: index)); // touching
      } else {
        extrema.add(PlotPoint(x, y, isMax ? PointKind.max : PointKind.min,
            curve: index));
      }
    }

    roots.sort((a, b) => a.x.compareTo(b.x));
    final tol = 1e-6 * (xMax - xMin);
    final uniq = <PlotPoint>[];
    for (final r in roots) {
      if (uniq.isEmpty || r.x - uniq.last.x > tol) uniq.add(r);
    }

    final out = [...uniq, ...extrema];
    if (xMin <= 0 && xMax >= 0 && !uniq.any((r) => r.x.abs() < 1e-9)) {
      final y0 = at(0);
      if (y0.isFinite) {
        out.add(PlotPoint(0, y0, PointKind.yIntercept, curve: index));
      }
    }
    out.sort((a, b) => a.x.compareTo(b.x));
    return out;
  }

  /// Points where this function meets [other] inside [xMin, xMax].
  List<PlotPoint> intersections(FunctionPlot other, double xMin, double xMax,
      {int steps = 1200}) {
    double d(double x) => at(x) - other.at(x);
    final h = (xMax - xMin) / steps;
    final xs = [for (var i = 0; i <= steps; i++) xMin + i * h];
    final ys = [for (final x in xs) d(x)];
    final found = <double>[];

    // Crossings: the difference changes sign.
    for (var i = 0; i < steps; i++) {
      final ya = ys[i], yb = ys[i + 1];
      if (ya.isNaN) continue;
      if (ya == 0) {
        if (i == 0 || ys[i - 1] != 0) found.add(xs[i]);
      } else if (!yb.isNaN && ya.sign * yb.sign < 0) {
        final r = Calculator._bisect(d, xs[i], xs[i + 1]);
        if (d(r).abs() <= math.min(ya.abs(), yb.abs())) found.add(r);
      }
    }
    if (ys.last == 0 && ys[steps - 1] != 0) found.add(xs.last);

    // Tangent curves: the difference touches zero without changing sign.
    for (var i = 1; i < steps; i++) {
      final a = ys[i - 1], b = ys[i], c = ys[i + 1];
      if (a.isNaN || b.isNaN || c.isNaN || b == 0) continue;
      if (a.sign == b.sign &&
          b.sign == c.sign &&
          b.abs() < a.abs() &&
          b.abs() <= c.abs()) {
        final r = Calculator._minimize(d, xs[i - 1], xs[i + 1]);
        if (d(r).abs() < 1e-9) found.add(r);
      }
    }

    found.sort();
    final out = <PlotPoint>[];
    final tol = 1e-6 * (xMax - xMin);
    double? last;
    for (final x in found) {
      if (last != null && x - last <= tol) continue;
      last = x;
      final y = at(x);
      if (y.isFinite) {
        out.add(PlotPoint(x, y, PointKind.intersection,
            curve: index, other: other.index));
      }
    }
    return out;
  }

  /// Definite integral from [a] to [b] (Simpson's rule).
  /// Throws FormatException if the function is undefined or blows up.
  double integrate(double a, double b, {int n = 4000}) {
    if (a == b) return 0;
    final h = (b - a) / n;
    var sum = 0.0;
    for (var i = 0; i <= n; i++) {
      final y = at(a + i * h);
      if (!y.isFinite) {
        throw FormatException(
            lastError?.message ?? 'Function is undefined on this interval');
      }
      if (y.abs() > 1e12) throw const FormatException('Integral diverges');
      final w = (i == 0 || i == n) ? 1 : (i.isOdd ? 4 : 2);
      sum += w * y;
    }
    return sum * h / 3;
  }

  double _refine(double a, double b, bool maximize) {
    final s = maximize ? -1.0 : 1.0;
    for (var i = 0; i < 100; i++) {
      final m1 = a + (b - a) / 3;
      final m2 = b - (b - a) / 3;
      if (s * at(m1) < s * at(m2)) {
        b = m2;
      } else {
        a = m1;
      }
    }
    return (a + b) / 2;
  }

  /// f'(x) by a five-point stencil. NaN where f is undefined nearby.
  double derivative(double x) {
    final h = 1e-3 * (1 + x.abs());
    final a = at(x - 2 * h), b = at(x - h), c = at(x + h), d = at(x + 2 * h);
    if (!(a.isFinite && b.isFinite && c.isFinite && d.isFinite)) {
      return double.nan;
    }
    return (a - 8 * b + 8 * c - d) / (12 * h);
  }
}

/// A function of the complex variable z, for the z-plane view.
class ComplexPlot {
  ComplexPlot(String expression, {this.degrees = false, this.vars = const {}})
      : _src = Calculator._normalize(expression.replaceAll('Z', 'z')),
        _cvars = Calculator._lift(vars);

  final String _src;
  final bool degrees;
  final Map<String, double> vars;
  final Map<String, Complex> _cvars;
  FormatException? lastError;

  /// f(z), or null where the function is undefined.
  Complex? at(Complex z) {
    try {
      return _ComplexParser(_src, degrees, {..._cvars, 'z': z}).parse();
    } on FormatException catch (e) {
      lastError = e;
      return null;
    }
  }

  /// Null if f is defined somewhere in the window, otherwise a message.
  String? problem(double xMin, double xMax, double yMin, double yMax) {
    lastError = null;
    for (var k = 0; k < 25; k++) {
      final z = Complex(xMin + (xMax - xMin) * ((k * 7) % 25 + 0.5) / 25,
          yMin + (yMax - yMin) * ((k * 3) % 25 + 0.5) / 25);
      final w = at(z);
      if (w != null && w.isFinite) return null;
    }
    return lastError?.message ?? 'Nothing to plot here';
  }

  List<Complex> zeros(double xMin, double xMax, double yMin, double yMax) =>
      _inside(Calculator._newtonRoots(at, xMin, xMax, yMin, yMax), xMin, xMax,
          yMin, yMax);

  /// Poles are the zeros of 1/f.
  List<Complex> poles(double xMin, double xMax, double yMin, double yMax) {
    Complex? g(Complex z) {
      final w = at(z);
      if (w == null || (w.re == 0 && w.im == 0)) return null;
      return Complex.one / w;
    }

    return _inside(Calculator._newtonRoots(g, xMin, xMax, yMin, yMax), xMin,
        xMax, yMin, yMax);
  }

  List<Complex> _inside(
          List<Complex> pts, double x0, double x1, double y0, double y1) =>
      [
        for (final p in pts)
          if (p.re >= x0 - 1e-9 &&
              p.re <= x1 + 1e-9 &&
              p.im >= y0 - 1e-9 &&
              p.im <= y1 + 1e-9)
            p,
      ];
}

/// Input for [renderDomainColoring]. Only plain data, so it can be sent to
/// a background isolate.
class DomainJob {
  const DomainJob({
    required this.expression,
    required this.degrees,
    required this.vars,
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.width,
    required this.height,
  });

  final String expression;
  final bool degrees;
  final Map<String, double> vars;
  final double xMin, xMax, yMin, yMax;
  final int width, height;
}

class DomainResult {
  const DomainResult(this.pixels, this.zeros, this.poles, this.error);

  /// RGBA bytes, width × height × 4.
  final Uint8List pixels;
  final List<Complex> zeros;
  final List<Complex> poles;
  final String? error;
}

/// Domain colouring: hue is the phase of f(z), brightness bands show |f(z)|.
/// Also finds zeros and poles in the window.
DomainResult renderDomainColoring(DomainJob j) {
  final plot = ComplexPlot(j.expression, degrees: j.degrees, vars: j.vars);
  final px = Uint8List(j.width * j.height * 4);
  final err = plot.problem(j.xMin, j.xMax, j.yMin, j.yMax);
  if (err != null) return DomainResult(px, const [], const [], err);

  for (var row = 0; row < j.height; row++) {
    final y = j.yMax - (row + 0.5) / j.height * (j.yMax - j.yMin);
    for (var col = 0; col < j.width; col++) {
      final x = j.xMin + (col + 0.5) / j.width * (j.xMax - j.xMin);
      final o = (row * j.width + col) * 4;
      final w = plot.at(Complex(x, y));
      if (w == null || !w.isFinite) {
        px[o] = 20;
        px[o + 1] = 20;
        px[o + 2] = 24;
        px[o + 3] = 255;
        continue;
      }
      final r = w.abs;
      final hue = (w.arg / (2 * math.pi)) % 1.0;
      final band = r == 0 ? 0.0 : (math.log(r) / math.ln2) % 1.0;
      _putHsv(px, o, hue, 0.85, 0.55 + 0.45 * band);
    }
  }
  return DomainResult(px, plot.zeros(j.xMin, j.xMax, j.yMin, j.yMax),
      plot.poles(j.xMin, j.xMax, j.yMin, j.yMax), null);
}

void _putHsv(Uint8List px, int o, double h, double s, double v) {
  final h6 = h * 6;
  final sector = h6.floor() % 6;
  final f = h6 - h6.floor();
  final p = v * (1 - s);
  final q = v * (1 - f * s);
  final t = v * (1 - (1 - f) * s);
  var r = v, g = t, b = p;
  switch (sector) {
    case 1:
      r = q; g = v; b = p;
    case 2:
      r = p; g = v; b = t;
    case 3:
      r = p; g = q; b = v;
    case 4:
      r = t; g = p; b = v;
    case 5:
      r = v; g = p; b = q;
  }
  px[o] = (r * 255).round();
  px[o + 1] = (g * 255).round();
  px[o + 2] = (b * 255).round();
  px[o + 3] = 255;
}
