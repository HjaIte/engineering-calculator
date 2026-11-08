part of '../calculator.dart';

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
