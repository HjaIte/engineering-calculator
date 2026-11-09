import 'dart:math' as math;
import 'dart:typed_data';

part 'src/parser.dart';
part 'src/rational.dart';
part 'src/complex.dart';
part 'src/plot.dart';
part 'src/response.dart';

class Calculator {
  /// Evaluates an expression like "2+3×4" or "sin(30)+√(16)".
  /// Throws FormatException on bad input.
  static double evaluate(String input,
      {bool degrees = false, Map<String, double> vars = const {}}) {
    return _Parser(_normalize(input), degrees, vars).parse();
  }

  /// Exact result as a fraction, or null if the expression can't be done
  /// exactly (functions, constants, variables, roots, huge numbers).
  static Rational? evaluateExact(String input) {
    try {
      return _RationalParser(_normalize(input)).parse();
    } on _NotExact {
      return null;
    } on FormatException {
      return null;
    }
  }

  static Map<String, Complex> _lift(Map<String, double> v) =>
      {for (final e in v.entries) e.key: Complex(e.value)};

  /// Evaluates with complex numbers. `i` is the imaginary unit and
  /// `r∠θ` is polar input. Throws FormatException on bad input.
  static Complex evaluateComplex(String input,
      {bool degrees = false,
      Map<String, double> vars = const {},
      Map<String, Complex> complexVars = const {}}) {
    final all = {..._lift(vars), ...complexVars};
    return _ComplexParser(_normalize(input), degrees, all).parse().cleaned();
  }

  static String _normalize(String input) => input
      .replaceAll('||', '∥')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('√', 'sqrt')
      .replaceAll('π', 'pi');

  /// Normal format: 5.0 -> "5", 0.30000000000000004 -> "0.3".
static String format(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e15) {
      return v.toInt().toString();
    }
    final s = v.toStringAsPrecision(12);
    final e = s.indexOf('e');
    if (e < 0) return _stripZeros(s);
    final mant = _stripZeros(s.substring(0, e));
    final exp = int.parse(s.substring(e + 1));
    return '$mant×10^$exp';
  }

  /// Engineering format: exponent is always a multiple of 3,
  /// mantissa between 1 and 999.  12345.678 -> "12.3457×10³".
  static String formatEngineering(double v, {int sig = 6}) {
    if (v == 0) return '0';
    var exp = (math.log(v.abs()) / math.ln10 / 3).floor() * 3;
    var m = v / math.pow(10.0, exp);
    // Rounding (or log precision) can push the mantissa to 1000.
    if (double.parse(m.abs().toStringAsPrecision(sig)) >= 1000) {
      exp += 3;
      m = v / math.pow(10.0, exp);
    }
    final s = _stripZeros(m.toStringAsPrecision(sig));
    if (exp == 0) return s;
    return '$s×10${_superscript(exp)}';
  }

  static const _siSymbol = {
    -12: 'p', -9: 'n', -6: 'µ', -3: 'm', 0: '', 3: 'k', 6: 'M', 9: 'G',
  };

  /// SI prefix format: 4700 -> "4.7k", 0.0033 -> "3.3m".
  /// Outside p..G it falls back to engineering format.
  static String formatSI(double v, {int sig = 6}) {
    if (v == 0) return '0';
    var exp = (math.log(v.abs()) / math.ln10 / 3).floor() * 3;
    var m = v / math.pow(10.0, exp);
    if (double.parse(m.abs().toStringAsPrecision(sig)) >= 1000) {
      exp += 3;
      m = v / math.pow(10.0, exp);
    }
    final p = _siSymbol[exp];
    if (p == null) return formatEngineering(v, sig: sig);
    return _stripZeros(m.toStringAsPrecision(sig)) + p;
  }

  /// "3+4i", "-2i", "5∠53.1301°" ...
  static String formatComplex(Complex z,
      {bool engineering = false,
      bool si = false,
      bool polar = false,
      bool degrees = false}) {
    String f(double v) =>
        si ? formatSI(v) : (engineering ? formatEngineering(v) : format(v));
    if (polar) {
      final r = z.abs;
      if (r == 0) return '0';
      var th = z.arg;
      var unit = '';
      if (degrees) {
        th = th * 180 / math.pi;
        unit = '°';
      }
      return '${f(r)}∠${f(th)}$unit';
    }
    if (z.im == 0) return f(z.re);
    final imText = z.im.abs() == 1 ? '' : f(z.im.abs());
    if (z.re == 0) return '${z.im < 0 ? '-' : ''}${imText}i';
    return '${f(z.re)}${z.im < 0 ? '-' : '+'}${imText}i';
  }

  /// Solves an equation like "x^2=4" for x by scanning [min, max] for roots.
  /// Input without "=" is treated as `expression = 0`.
  static List<double> solve(String equation,
      {String variable = 'x',
      bool degrees = false,
      Map<String, double> vars = const {},
      double min = -100,
      double max = 100,
      int steps = 8000}) {
    final parts = equation.split('=');
    if (parts.length > 2) throw const FormatException('Only one = allowed');
    final lhs = _normalize(parts[0]);
    final rhs = parts.length == 2 ? _normalize(parts[1]) : '0';
    if (lhs.trim().isEmpty || rhs.trim().isEmpty) {
      throw const FormatException('Incomplete equation');
    }

    FormatException? lastError;
    double f(double v) {
      try {
        final all = {...vars, variable: v};
        return _Parser(lhs, degrees, all).parse() -
            _Parser(rhs, degrees, all).parse();
      } on FormatException catch (e) {
        lastError = e;
        return double.nan;
      }
    }

    final h = (max - min) / steps;
    final xs = [for (var i = 0; i <= steps; i++) min + i * h];
    final ys = [for (final x in xs) f(x)];

    // Syntax errors show up as NaN everywhere, so report the real message.
    if (ys.every((y) => y.isNaN)) {
      throw lastError ?? const FormatException('No solution found');
    }
    if (ys.every((y) => y == 0)) {
      throw const FormatException('True for every x');
    }

    final roots = <double>[];

    // 1) Sign changes between neighbouring samples -> bisection.
    for (var i = 0; i < steps; i++) {
      final ya = ys[i], yb = ys[i + 1];
      if (ya.isNaN || yb.isNaN) continue;
      if (ya == 0) {
        roots.add(xs[i]);
      } else if (ya.sign * yb.sign < 0) {
        final r = _bisect(f, xs[i], xs[i + 1]);
        // A real root is far smaller than the samples; a pole (1/x) is not.
        if (f(r).abs() <= math.min(ya.abs(), yb.abs())) roots.add(r);
      }
    }

    // 2) Touching roots like (x-1)^2 never change sign: look for minima of |f|.
    for (var i = 1; i < steps; i++) {
      final a = ys[i - 1], b = ys[i], c = ys[i + 1];
      if (a.isNaN || b.isNaN || c.isNaN || b == 0) continue;
      if (a.sign == b.sign &&
          b.sign == c.sign &&
          b.abs() < a.abs() &&
          b.abs() <= c.abs()) {
        final r = _minimize(f, xs[i - 1], xs[i + 1]);
        if (f(r).abs() < 1e-9) roots.add(r);
      }
    }

    roots.sort();
    final out = <double>[];
    for (final r in roots) {
      final v = r.abs() < 1e-12 ? 0.0 : r;
      if (out.isEmpty || (v - out.last).abs() > 1e-7) out.add(v);
    }
    return out;
  }

  /// Solves an equation in the complex plane (all roots near the origin).
  static List<Complex> solveComplex(String equation,
      {String variable = 'x',
      bool degrees = false,
      Map<String, double> vars = const {}}) {
    final parts = equation.split('=');
    if (parts.length > 2) throw const FormatException('Only one = allowed');
    final lhs = _normalize(parts[0]);
    final rhs = parts.length == 2 ? _normalize(parts[1]) : '0';
    if (lhs.trim().isEmpty || rhs.trim().isEmpty) {
      throw const FormatException('Incomplete equation');
    }
    final base = _lift(vars);
    FormatException? lastError;
    Complex? f(Complex z) {
      try {
        final all = {...base, variable: z};
        return _ComplexParser(lhs, degrees, all).parse() -
            _ComplexParser(rhs, degrees, all).parse();
      } on FormatException catch (e) {
        lastError = e;
        return null;
      }
    }

    const probes = [Complex(0.5, 0.25), Complex(1.5, -0.5), Complex(-2, 1)];
    final vals = [for (final p in probes) f(p)];
    if (vals.every((v) => v == null)) {
      throw lastError ?? const FormatException('Cannot solve');
    }
    if (vals.every((v) => v != null && v.abs < 1e-12)) {
      throw const FormatException('True for every x');
    }
    return _newtonRoots(f, -10, 10, -10, 10);
  }

  /// Complex Newton's method from a grid of starting points. Returns the
  /// distinct roots found, sorted by real part. [f] returns null where the
  /// function is undefined.
  static List<Complex> _newtonRoots(Complex? Function(Complex) f, double xMin,
      double xMax, double yMin, double yMax,
      {int grid = 13}) {
    final found = <Complex>[];
    for (var a = 0; a < grid; a++) {
      for (var b = 0; b < grid; b++) {
        var z = Complex(xMin + (xMax - xMin) * (a + 0.37) / grid,
            yMin + (yMax - yMin) * (b + 0.61) / grid);
        var ok = false;
        for (var it = 0; it < 80; it++) {
          final fz = f(z);
          if (fz == null || !fz.isFinite) break;
          final h = 1e-6 * (1 + z.abs);
          final fp = f(z + Complex(h));
          final fm = f(z - Complex(h));
          if (fp == null || fm == null) break;
          final d = (fp - fm) * Complex(0.5 / h);
          if (!d.isFinite || d.abs == 0) break;
          final step = fz / d;
          z = z - step;
          if (!z.isFinite || z.abs > 1e4) break;
          if (step.abs < 1e-13 * (1 + z.abs)) {
            ok = true;
            break;
          }
        }
        if (!ok) continue;
        final check = f(z);
        if (check == null || check.abs > 1e-7) continue;
        final r = Complex(z.re.abs() < 1e-9 ? 0 : z.re,
            z.im.abs() < 1e-9 ? 0 : z.im);
        if (found.any((q) => (q - r).abs < 1e-6 * (1 + r.abs))) continue;
        if (found.length < 60) found.add(r);
      }
    }
    found.sort((p, q) => (p.re - q.re).abs() < 1e-9
        ? p.im.compareTo(q.im)
        : p.re.compareTo(q.re));
    return found;
  }

  static double _bisect(double Function(double) f, double a, double b) {
    var fa = f(a);
    for (var i = 0; i < 80; i++) {
      final m = (a + b) / 2;
      final fm = f(m);
      if (fm == 0) return m;
      if (fa.sign != fm.sign) {
        b = m;
      } else {
        a = m;
        fa = fm;
      }
    }
    return (a + b) / 2;
  }

  static double _minimize(double Function(double) f, double a, double b) {
    for (var i = 0; i < 100; i++) {
      final m1 = a + (b - a) / 3;
      final m2 = b - (b - a) / 3;
      if (f(m1).abs() < f(m2).abs()) {
        b = m2;
      } else {
        a = m1;
      }
    }
    return (a + b) / 2;
  }

  static String _stripZeros(String s) {
    if (!s.contains('.')) return s;
    return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  static String _superscript(int n) {
    const map = {
      '-': '⁻', '0': '⁰', '1': '¹', '2': '²', '3': '³',
      '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹',
    };
    return n.toString().split('').map((c) => map[c]!).join();
  }
}
