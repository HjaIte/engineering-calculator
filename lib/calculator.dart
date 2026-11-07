import 'dart:math' as math;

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

  static String _normalize(String input) => input
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('√', 'sqrt')
      .replaceAll('π', 'pi');

  /// Normal format: 5.0 -> "5", 0.30000000000000004 -> "0.3".
  static String format(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e15) {
      return v.toInt().toString();
    }
    var s = v.toStringAsPrecision(12);
    if (s.contains('e')) return s;
    return _stripZeros(s);
  }

  /// Engineering format: exponent is always a multiple of 3,
  /// mantissa between 1 and 999.  12345.678 -> "12.3457×10³".
  static String formatEngineering(double v, {int sig = 6}) {
    if (v == 0) return '0';
    var exp = (math.log(v.abs()) / math.ln10 / 3).floor() * 3;
    var m = v / math.pow(10, exp);
    // Rounding (or log precision) can push the mantissa to 1000.
    if (double.parse(m.abs().toStringAsPrecision(sig)) >= 1000) {
      exp += 3;
      m = v / math.pow(10, exp);
    }
    final s = _stripZeros(m.toStringAsPrecision(sig));
    if (exp == 0) return s;
    return '$s×10${_superscript(exp)}';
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

/// Recursive descent parser. Each method handles one precedence level:
/// expression (+ -) -> term (* /) -> unary (-) -> power (^) -> postfix (!) -> primary
class _Parser {
  _Parser(this.s, this.degrees, this.vars);

  final String s;
  final bool degrees;
  final Map<String, double> vars;
  int pos = 0;

  double parse() {
    final v = _expression();
    _skipSpaces();
    if (pos < s.length) {
      throw FormatException('Unexpected "${s[pos]}"');
    }
    if (v.isNaN || v.isInfinite) {
      throw const FormatException('Math error');
    }
    return v;
  }

  double _expression() {
    var v = _term();
    while (true) {
      if (_eat('+')) {
        v += _term();
      } else if (_eat('-')) {
        v -= _term();
      } else {
        return v;
      }
    }
  }

  double _term() {
    var v = _unary();
    while (true) {
      if (_eat('*')) {
        v *= _unary();
      } else if (_eat('/')) {
        final divisor = _unary();
        if (divisor == 0) {
          throw const FormatException('Cannot divide by zero');
        }
        v /= divisor;
      } else if (_startsOperand()) {
        v *= _unary(); // implicit: 2x, 2π, 2(3+4), 2sin(x)
      } else {
        return v;
      }
    }
  }

  bool _startsOperand() {
    _skipSpaces();
    return pos < s.length && (_isLetter(s.codeUnitAt(pos)) || s[pos] == '(');
  }

  double _unary() {
    if (_eat('-')) return -_unary();
    if (_eat('+')) return _unary();
    return _power();
  }

  double _power() {
    final base = _postfix();
    if (_eat('^')) {
      return math.pow(base, _unary()).toDouble(); // right-associative
    }
    return base;
  }

  double _postfix() {
    var v = _primary();
    while (_eat('!')) {
      v = _factorial(v);
    }
    return v;
  }

  double _factorial(double n) {
    if (n < 0 || n != n.roundToDouble()) {
      throw const FormatException('Factorial needs a whole number ≥ 0');
    }
    if (n > 170) throw const FormatException('Math error'); // 171! overflows
    var r = 1.0;
    for (var i = 2; i <= n; i++) {
      r *= i;
    }
    return r;
  }

  double _primary() {
    _skipSpaces();
    if (pos < s.length && _isLetter(s.codeUnitAt(pos))) {
      return _named();
    }
    if (_eat('(')) {
      final v = _expression();
      if (!_eat(')')) {
        throw const FormatException('Missing )');
      }
      return v;
    }
    return _number();
  }

  /// A constant, a variable, or a function call like sin(...).
    static const _functions = {
    'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'sqrt', 'ln', 'log',
  };

  /// Reads a run of letters, then keeps only the longest known name at its
  /// start, so "Asin" becomes A followed by sin, and "Ans" stays one name.
  String _readName() {
    final start = pos;
    while (pos < s.length && _isLetter(s.codeUnitAt(pos))) {
      pos++;
    }
    final run = s.substring(start, pos);
    for (var len = run.length; len > 0; len--) {
      final cand = run.substring(0, len);
      if (vars.containsKey(cand) ||
          _functions.contains(cand) ||
          cand == 'pi' ||
          cand == 'e') {
        pos = start + len;
        return cand;
      }
    }
    return run;
  }

  /// A constant, a variable, or a function call like sin(...).
  double _named() {
    final name = _readName();
    if (name == 'pi') return math.pi;
    if (vars.containsKey(name)) return vars[name]!;
    if (name == 'e') return math.e;
    if (!_eat('(')) {
      throw FormatException('Unknown variable "$name"');
    }
    final x = _expression();
    if (!_eat(')')) {
      throw const FormatException('Missing )');
    }
    return _apply(name, x);
  }

  double _apply(String name, double x) {
    final rad = degrees ? x * math.pi / 180 : x;
    switch (name) {
      case 'sin':
        return _clean(math.sin(rad));
      case 'cos':
        return _clean(math.cos(rad));
      case 'tan':
        if (math.cos(rad).abs() < 1e-12) {
          throw const FormatException('Math error');
        }
        return _clean(math.tan(rad));
      case 'asin':
        if (x < -1 || x > 1) throw const FormatException('Math error');
        return _clean(_toAngle(math.asin(x)));
      case 'acos':
        if (x < -1 || x > 1) throw const FormatException('Math error');
        return _clean(_toAngle(math.acos(x)));
      case 'atan':
        return _clean(_toAngle(math.atan(x)));
      case 'sqrt':
        if (x < 0) throw const FormatException('Math error');
        return math.sqrt(x);
      case 'ln':
        if (x <= 0) throw const FormatException('Math error');
        return math.log(x);
      case 'log':
        if (x <= 0) throw const FormatException('Math error');
        return math.log(x) / math.ln10;
      default:
        throw FormatException('Unknown function "$name"');
    }
  }

  /// Turns sin(180°) = 1.2e-16 into 0.
  double _clean(double v) => v.abs() < 1e-12 ? 0 : v;

  /// Converts an angle result to degrees when DEG mode is on.
  double _toAngle(double rad) => degrees ? rad * 180 / math.pi : rad;

  bool _isLetter(int c) => (c >= 97 && c <= 122) || (c >= 65 && c <= 90);

  double _number() {
    _skipSpaces();
    final start = pos;
    while (pos < s.length) {
      final c = s.codeUnitAt(pos);
      if ((c >= 48 && c <= 57) || c == 46) {
        pos++;
      } else {
        break;
      }
    }
    if (start == pos) {
      throw const FormatException('Invalid expression');
    }
    final v = double.tryParse(s.substring(start, pos));
    if (v == null) {
      throw const FormatException('Invalid number');
    }
    return v;
  }

  bool _eat(String c) {
    _skipSpaces();
    if (pos < s.length && s[pos] == c) {
      pos++;
      return true;
    }
    return false;
  }

  void _skipSpaces() {
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }
  }
}

/// An exact fraction in lowest terms. The denominator is always positive.
class Rational {
  Rational._(this.numerator, this.denominator);

  factory Rational(BigInt n, [BigInt? d]) {
    var num = n;
    var den = d ?? BigInt.one;
    if (den == BigInt.zero) {
      throw const FormatException('Cannot divide by zero');
    }
    if (den.isNegative) {
      num = -num;
      den = -den;
    }
    final g = num.gcd(den);
    if (g > BigInt.one) {
      num = num ~/ g;
      den = den ~/ g;
    }
    return Rational._(num, den);
  }

  final BigInt numerator;
  final BigInt denominator;

  bool get isInteger => denominator == BigInt.one;

  Rational operator +(Rational o) => Rational(
      numerator * o.denominator + o.numerator * denominator,
      denominator * o.denominator);

  Rational operator -(Rational o) => Rational(
      numerator * o.denominator - o.numerator * denominator,
      denominator * o.denominator);

  Rational operator *(Rational o) =>
      Rational(numerator * o.numerator, denominator * o.denominator);

  Rational operator /(Rational o) =>
      Rational(numerator * o.denominator, denominator * o.numerator);

  Rational operator -() => Rational._(-numerator, denominator);

  Rational pow(int e) {
    if (e >= 0) return Rational._(numerator.pow(e), denominator.pow(e));
    return Rational(denominator.pow(-e), numerator.pow(-e));
  }

  @override
  String toString() => isInteger ? '$numerator' : '$numerator/$denominator';
}

class _NotExact implements Exception {
  const _NotExact();
}

/// Same grammar as _Parser, but with exact fractions. Anything it can't do
/// exactly (letters, non-integer powers, huge values) throws _NotExact.
class _RationalParser {
  _RationalParser(this.s);

  final String s;
  int pos = 0;

  Rational parse() {
    final v = _expression();
    _skipSpaces();
    if (pos < s.length) throw const _NotExact();
    return v;
  }

  Rational _expression() {
    var v = _term();
    while (true) {
      if (_eat('+')) {
        v = _check(v + _term());
      } else if (_eat('-')) {
        v = _check(v - _term());
      } else {
        return v;
      }
    }
  }

  Rational _term() {
    var v = _unary();
    while (true) {
      if (_eat('*')) {
        v = _check(v * _unary());
      } else if (_eat('/')) {
        v = _check(v / _unary());
      } else if (_startsParen()) {
        v = _check(v * _unary()); // implicit: 2(1÷2)
      } else {
        return v;
      }
    }
  }

  bool _startsParen() {
    _skipSpaces();
    return pos < s.length && s[pos] == '(';
  }

  Rational _unary() {
    if (_eat('-')) return -_unary();
    if (_eat('+')) return _unary();
    return _power();
  }

  Rational _power() {
    final base = _postfix();
    if (_eat('^')) {
      final e = _unary();
      if (!e.isInteger || e.numerator.abs() > BigInt.from(1000)) {
        throw const _NotExact();
      }
      return _check(base.pow(e.numerator.toInt()));
    }
    return base;
  }

  Rational _postfix() {
    var v = _primary();
    while (_eat('!')) {
      if (!v.isInteger ||
          v.numerator.isNegative ||
          v.numerator > BigInt.from(170)) {
        throw const _NotExact();
      }
      var r = BigInt.one;
      for (var i = 2; i <= v.numerator.toInt(); i++) {
        r *= BigInt.from(i);
      }
      v = Rational(r);
    }
    return v;
  }

  Rational _primary() {
    _skipSpaces();
    if (_eat('(')) {
      final v = _expression();
      if (!_eat(')')) throw const _NotExact();
      return v;
    }
    return _number();
  }

  /// "0.25" becomes 25/100 exactly, with no double involved.
  Rational _number() {
    _skipSpaces();
    final start = pos;
    while (pos < s.length) {
      final c = s.codeUnitAt(pos);
      if ((c >= 48 && c <= 57) || c == 46) {
        pos++;
      } else {
        break;
      }
    }
    final text = s.substring(start, pos);
    final parts = text.split('.');
    if (text.isEmpty || text == '.' || parts.length > 2) {
      throw const _NotExact();
    }
    final whole = parts[0].isEmpty ? '0' : parts[0];
    final frac = parts.length == 2 ? parts[1] : '';
    return Rational(
        BigInt.parse(whole + frac), BigInt.from(10).pow(frac.length));
  }

  Rational _check(Rational r) {
    if (r.numerator.bitLength > 2000 || r.denominator.bitLength > 2000) {
      throw const _NotExact();
    }
    return r;
  }

  bool _eat(String c) {
    _skipSpaces();
    if (pos < s.length && s[pos] == c) {
      pos++;
      return true;
    }
    return false;
  }

  void _skipSpaces() {
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }
  }
}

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
}