import 'dart:math' as math;

class Calculator {
  /// Evaluates an expression like "2+3×4" or "sin(30)+√(16)".
  /// Throws FormatException on bad input.
  static double evaluate(String input, {bool degrees = false}) {
    final cleaned = input
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('√', 'sqrt')
        .replaceAll('π', 'pi');
    return _Parser(cleaned, degrees).parse();
  }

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

  /// Returns the lowest-terms fraction (e.g. "3/4") if the expression
  /// contains a division and no functions, and the result isn't an integer.
  /// Otherwise returns null.
  static String? toFraction(String input, double v,
      {int maxDenominator = 100000}) {
    if (!input.contains('÷')) return null;
    if (RegExp(r'[a-zπ√]').hasMatch(input)) return null;
    if (v == v.roundToDouble() || v.abs() > 1e9) return null;

    final neg = v < 0;
    final x = v.abs();
    // Continued fraction expansion; the result is automatically in lowest terms.
    int h0 = 0, h1 = 1, k0 = 1, k1 = 0;
    var r = x;
    for (var i = 0; i < 40; i++) {
      final a = r.floor();
      final h2 = a * h1 + h0;
      final k2 = a * k1 + k0;
      if (k2 > maxDenominator) return null;
      h0 = h1;
      h1 = h2;
      k0 = k1;
      k1 = k2;
      if ((x - h1 / k1).abs() <= 1e-12 * x) {
        if (k1 == 1) return null;
        return '${neg ? '-' : ''}$h1/$k1';
      }
      final frac = r - a;
      if (frac < 1e-15) break;
      r = 1 / frac;
    }
    return null;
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
/// expression (+ -) -> term (* /) -> unary (-) -> power (^) -> primary
class _Parser {
  _Parser(this.s, this.degrees);

  final String s;
  final bool degrees;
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
      } else {
        return v;
      }
    }
  }

  double _unary() {
    if (_eat('-')) return -_unary();
    if (_eat('+')) return _unary();
    return _power();
  }

  double _power() {
    final base = _primary();
    if (_eat('^')) {
      return math.pow(base, _unary()).toDouble(); // right-associative
    }
    return base;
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

  /// A constant (pi) or a function call like sin(...).
  double _named() {
    final start = pos;
    while (pos < s.length && _isLetter(s.codeUnitAt(pos))) {
      pos++;
    }
    final name = s.substring(start, pos);
    if (name == 'pi') return math.pi;
    if (!_eat('(')) {
      throw FormatException('Missing ( after $name');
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

  bool _isLetter(int c) => c >= 97 && c <= 122;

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