import 'dart:math' as math;
import 'dart:typed_data';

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

  static const _siSymbol = {
    -12: 'p', -9: 'n', -6: 'µ', -3: 'm', 0: '', 3: 'k', 6: 'M', 9: 'G',
  };

  /// SI prefix format: 4700 -> "4.7k", 0.0033 -> "3.3m".
  /// Outside p..G it falls back to engineering format.
  static String formatSI(double v, {int sig = 6}) {
    if (v == 0) return '0';
    var exp = (math.log(v.abs()) / math.ln10 / 3).floor() * 3;
    var m = v / math.pow(10, exp);
    if (double.parse(m.abs().toStringAsPrecision(sig)) >= 1000) {
      exp += 3;
      m = v / math.pow(10, exp);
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
      } else if (_eat('∥')) {
        v = _parallel(v, _unary());
      } else if (_startsOperand()) {
        v *= _unary(); // implicit: 2x, 2π, 2(3+4), 2sin(x)
      } else {
        return v;
      }
    }
  }

  double _parallel(double a, double b) {
    if (a == 0 || b == 0) return 0;
    if (a + b == 0) throw const FormatException('Cannot divide by zero');
    return a * b / (a + b);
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

  static const _functions = {
    'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'sqrt', 'ln', 'log',
    'abs', 'exp',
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
    if (name == 'i' && !vars.containsKey('i')) {
      throw const FormatException('i needs ℂ mode');
    }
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
      case 'abs':
        return x.abs();
      case 'exp':
        return math.exp(x);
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
    final e = _siAt(s, pos);
    if (e == null) return v;
    pos++;
    return e >= 0 ? v * math.pow(10, e) : v / math.pow(10, -e);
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
      } else if (_eat('∥')) {
        final b = _unary();
        v = (v.numerator == BigInt.zero || b.numerator == BigInt.zero)
            ? Rational(BigInt.zero)
            : _check(v * b / (v + b));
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
    var r = Rational(
        BigInt.parse(whole + frac), BigInt.from(10).pow(frac.length));
    final e = _siAt(s, pos);
    if (e != null) {
      pos++;
      final f = Rational(BigInt.from(10).pow(e.abs()));
      r = e >= 0 ? r * f : r / f;
    }
    return r;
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

/// A complex number a + bi.
class Complex {
  const Complex(this.re, [this.im = 0]);

  static const zero = Complex(0);
  static const one = Complex(1);
  static const i = Complex(0, 1);

  final double re;
  final double im;

  double get abs => math.sqrt(re * re + im * im);
  double get arg => math.atan2(im, re);
  bool get isFinite => re.isFinite && im.isFinite;

  Complex operator +(Complex o) => Complex(re + o.re, im + o.im);
  Complex operator -(Complex o) => Complex(re - o.re, im - o.im);
  Complex operator *(Complex o) =>
      Complex(re * o.re - im * o.im, re * o.im + im * o.re);
  Complex operator /(Complex o) {
    final d = o.re * o.re + o.im * o.im;
    return Complex((re * o.re + im * o.im) / d, (im * o.re - re * o.im) / d);
  }

  // 0.0 - x avoids producing -0.0, which would flip branch cuts (ln, sqrt, atan2).
  Complex operator -() => Complex(0.0 - re, 0.0 - im);

  Complex conj() => Complex(re, 0.0 - im);

  /// Removes rounding noise like 1.2e-16 next to a much larger part.
  Complex cleaned() {
    final m = math.max(re.abs(), im.abs());
    if (m == 0) return this;
    return Complex(re.abs() < 1e-12 * m ? 0 : re, im.abs() < 1e-12 * m ? 0 : im);
  }

  Complex exp() {
    final m = math.exp(re);
    return Complex(m * math.cos(im), m * math.sin(im));
  }

  /// Principal value.
  Complex ln() {
    if (re == 0 && im == 0) throw const FormatException('Math error');
    return Complex(math.log(abs), arg);
  }

  Complex sqrt() {
    final r = abs;
    final a = math.sqrt((r + re) / 2);
    final b = math.sqrt(math.max(0.0, (r - re) / 2));
    return Complex(a, im < 0 ? -b : b);
  }

  Complex pow(Complex w) {
    // Whole-number powers by repeated multiplication: i^2 is exactly -1.
    if (w.im == 0 && w.re == w.re.roundToDouble() && w.re.abs() <= 1000) {
      var n = w.re.toInt().abs();
      var result = Complex.one;
      var base = this;
      while (n > 0) {
        if (n.isOdd) result = result * base;
        base = base * base;
        n >>= 1;
      }
      if (w.re < 0) {
        if (re == 0 && im == 0) {
          throw const FormatException('Cannot divide by zero');
        }
        return Complex.one / result;
      }
      return result;
    }
    if (re == 0 && im == 0) {
      if (w.re > 0) return Complex.zero;
      throw const FormatException('Math error');
    }
    return (w * ln()).exp();
  }

  static double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
  static double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;

  Complex sin() => Complex(math.sin(re) * _cosh(im), math.cos(re) * _sinh(im));
  Complex cos() =>
      Complex(math.cos(re) * _cosh(im), -math.sin(re) * _sinh(im));
  Complex tan() {
    final c = cos();
    if (c.abs < 1e-12) throw const FormatException('Math error');
    return sin() / c;
  }

  Complex asin() {
    final w = (Complex.one - this * this).sqrt();
    return (Complex.i * this + w).ln() * const Complex(0, -1);
  }

  Complex acos() => const Complex(math.pi / 2) - asin();

  Complex atan() {
    final iz = Complex.i * this;
    return const Complex(0, 0.5) *
        ((Complex.one - iz).ln() - (Complex.one + iz).ln());
  }

  @override
  String toString() => '$re${im < 0 ? '-' : '+'}${im.abs()}i';
}

/// Same grammar as _Parser, but over complex numbers.
/// Extras: the constant i and polar input r∠θ.
class _ComplexParser {
  _ComplexParser(this.s, this.degrees, this.vars);

  final String s;
  final bool degrees;
  final Map<String, Complex> vars;
  int pos = 0;

  static const _functions = {
    'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'sqrt', 'ln', 'log',
    'exp', 'abs', 'arg', 'conj', 're', 'im',
  };

  Complex parse() {
    final v = _expression();
    _skipSpaces();
    if (pos < s.length) {
      throw FormatException('Unexpected "${s[pos]}"');
    }
    if (!v.isFinite) throw const FormatException('Math error');
    return v;
  }

  Complex _expression() {
    var v = _term();
    while (true) {
      if (_eat('+')) {
        v = v + _term();
      } else if (_eat('-')) {
        v = v - _term();
      } else {
        return v;
      }
    }
  }

  Complex _parallel(Complex a, Complex b) {
    if (a.abs == 0 || b.abs == 0) return Complex.zero;
    final sum = a + b;
    if (sum.abs == 0) throw const FormatException('Cannot divide by zero');
    return a * b / sum;
  }

  Complex _term() {
    var v = _unary();
    while (true) {
      if (_eat('*')) {
        v = v * _unary();
      } else if (_eat('/')) {
        final d = _unary();
        if (d.re == 0 && d.im == 0) {
          throw const FormatException('Cannot divide by zero');
        }
        v = v / d;
      } else if (_eat('∠')) {
        final a = _unary();
        if (a.im != 0) throw const FormatException('Angle must be real');
        final rad = degrees ? a.re * math.pi / 180 : a.re;
        v = v * Complex(math.cos(rad), math.sin(rad));
      } else if (_eat('∥')) {
        v = _parallel(v, _unary());
      } else if (_startsOperand()) {
        v = v * _unary(); // implicit: 2i, 2(1+i), 3sin(z)
      } else {
        return v;
      }
    }
  }

  bool _startsOperand() {
    _skipSpaces();
    return pos < s.length && (_isLetter(s.codeUnitAt(pos)) || s[pos] == '(');
  }

  Complex _unary() {
    if (_eat('-')) return -_unary();
    if (_eat('+')) return _unary();
    return _power();
  }

  Complex _power() {
    final base = _postfix();
    if (_eat('^')) return base.pow(_unary()); // right-associative
    return base;
  }

  Complex _postfix() {
    var v = _primary();
    while (_eat('!')) {
      if (v.im != 0 || v.re < 0 || v.re != v.re.roundToDouble()) {
        throw const FormatException('Factorial needs a whole number ≥ 0');
      }
      if (v.re > 170) throw const FormatException('Math error');
      var r = 1.0;
      for (var k = 2; k <= v.re; k++) {
        r *= k;
      }
      v = Complex(r);
    }
    return v;
  }

  Complex _primary() {
    _skipSpaces();
    if (pos < s.length && _isLetter(s.codeUnitAt(pos))) return _named();
    if (_eat('(')) {
      final v = _expression();
      if (!_eat(')')) throw const FormatException('Missing )');
      return v;
    }
    return _number();
  }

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
          cand == 'e' ||
          cand == 'i') {
        pos = start + len;
        return cand;
      }
    }
    return run;
  }

  Complex _named() {
    final name = _readName();
    if (name == 'pi') return const Complex(math.pi);
    if (vars.containsKey(name)) return vars[name]!;
    if (name == 'i') return Complex.i;
    if (name == 'e') return const Complex(math.e);
    if (!_eat('(')) throw FormatException('Unknown variable "$name"');
    final x = _expression();
    if (!_eat(')')) throw const FormatException('Missing )');
    return _apply(name, x);
  }

  Complex _toRad(Complex z) => degrees ? z * const Complex(math.pi / 180) : z;
  Complex _fromRad(Complex z) => degrees ? z * Complex(180 / math.pi) : z;

  Complex _apply(String name, Complex z) {
    switch (name) {
      case 'sin':
        return _toRad(z).sin();
      case 'cos':
        return _toRad(z).cos();
      case 'tan':
        return _toRad(z).tan();
      case 'asin':
        return _fromRad(z.asin());
      case 'acos':
        return _fromRad(z.acos());
      case 'atan':
        return _fromRad(z.atan());
      case 'sqrt':
        return z.sqrt();
      case 'ln':
        return z.ln();
      case 'log':
        return z.ln() / const Complex(math.ln10);
      case 'exp':
        return z.exp();
      case 'abs':
        return Complex(z.abs);
      case 'arg':
        return Complex(degrees ? z.arg * 180 / math.pi : z.arg);
      case 'conj':
        return z.conj();
      case 're':
        return Complex(z.re);
      case 'im':
        return Complex(z.im);
      default:
        throw FormatException('Unknown function "$name"');
    }
  }

  bool _isLetter(int c) => (c >= 97 && c <= 122) || (c >= 65 && c <= 90);

  Complex _number() {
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
    if (start == pos) throw const FormatException('Invalid expression');
    final v = double.tryParse(s.substring(start, pos));
    if (v == null) throw const FormatException('Invalid number');
    final e = _siAt(s, pos);
    if (e == null) return Complex(v);
    pos++;
    return Complex(e >= 0 ? v * math.pow(10, e) : v / math.pow(10, -e));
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
const _siExp = {
  'p': -12, 'n': -9, 'u': -6, 'µ': -6, 'm': -3, 'k': 3, 'M': 6, 'G': 9,
};

/// Exponent of an SI prefix at s[pos], if it directly follows a number and
/// is not the start of a longer name (so "2pi" is not 2 pico-i).
int? _siAt(String s, int pos) {
  if (pos >= s.length) return null;
  final e = _siExp[s[pos]];
  if (e == null) return null;
  if (pos + 1 < s.length) {
    final c = s.codeUnitAt(pos + 1);
    if ((c >= 97 && c <= 122) || (c >= 65 && c <= 90)) return null;
  }
  return e;
}

class ResponsePoint {
  const ResponsePoint(this.w, this.db, this.phase);

  /// rad/s for H(s), rad/sample for H(z).
  final double w;
  final double db;

  /// Degrees, unwrapped so it can pass through ±180.
  final double phase;
}

/// Frequency response of H(s) (s = jω) or H(z) (z = e^jω).
class FrequencyResponse {
  FrequencyResponse(String expression,
      {required this.discrete, this.vars = const {}})
      : _src = Calculator._normalize(
            expression.replaceAll('S', 's').replaceAll('Z', 'z')),
        _cvars = Calculator._lift(vars);

  final String _src;
  final bool discrete;
  final Map<String, double> vars;
  final Map<String, Complex> _cvars;
  FormatException? lastError;

  Complex? at(double w) {
    final p = discrete ? Complex(math.cos(w), math.sin(w)) : Complex(0, w);
    try {
      return _ComplexParser(_src, false, {..._cvars, discrete ? 'z' : 's': p})
          .parse();
    } on FormatException catch (e) {
      lastError = e;
      return null;
    }
  }

  double _w(double w0, double w1, double t, bool log) =>
      log ? w0 * math.pow(w1 / w0, t) : w0 + (w1 - w0) * t;

  /// Null if H is defined somewhere in the range, otherwise a message.
  String? problem(double w0, double w1, {bool log = true}) {
    lastError = null;
    for (var i = 0; i <= 30; i++) {
      final h = at(_w(w0, w1, i / 30, log));
      if (h != null && h.isFinite && h.abs > 1e-12) return null;
    }
    return lastError?.message ?? 'Nothing to plot here';
  }

  List<ResponsePoint> sample(double w0, double w1,
      {bool log = true, int n = 400}) {
    final out = <ResponsePoint>[];
    double? prev;
    var offset = 0.0;
    for (var i = 0; i <= n; i++) {
      final w = _w(w0, w1, i / n, log);
      final h = at(w);
      if (h == null || !h.isFinite || h.abs < 1e-12) continue;
      final raw = h.arg * 180 / math.pi;
      if (prev != null) {
        final d = raw - prev;
        if (d > 180) {
          offset -= 360;
        } else if (d < -180) {
          offset += 360;
        }
      }
      prev = raw;
      out.add(ResponsePoint(w, 20 * math.log(h.abs) / math.ln10, raw + offset));
    }
    return out;
  }

  /// Where the magnitude crosses [levelDb] (linear interpolation).
  static List<ResponsePoint> crossings(List<ResponsePoint> p, double levelDb,
      {bool log = true}) {
    final out = <ResponsePoint>[];
    for (var i = 0; i + 1 < p.length; i++) {
      final a = p[i], b = p[i + 1];
      final d0 = a.db - levelDb, d1 = b.db - levelDb;
      if ((d0 <= 0) == (d1 <= 0)) continue;
      final t = d0 / (d0 - d1);
      final w = log ? a.w * math.pow(b.w / a.w, t) : a.w + (b.w - a.w) * t;
      out.add(ResponsePoint(w, levelDb, a.phase + (b.phase - a.phase) * t));
    }
    return out;
  }
}