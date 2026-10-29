import 'dart:math' as math;

class Calculator {
  /// Evaluates an expression like "2+3×4". Throws FormatException on bad input.
  static double evaluate(String input) {
    final parser = _Parser(input.replaceAll('×', '*').replaceAll('÷', '/'));
    return parser.parse();
  }

  /// Turns 5.0 into "5" and 0.30000000000000004 into "0.3".
  static String format(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e15) {
      return v.toInt().toString();
    }
    var s = v.toStringAsPrecision(12);
    if (s.contains('e')) {
      return s;
    }
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }
}

/// Recursive descent parser. Each method handles one precedence level:
/// expression (+ -) -> term (* /) -> unary (-) -> power (^) -> primary
class _Parser {
  _Parser(this.s);

  final String s;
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
    if (_eat('(')) {
      final v = _expression();
      if (!_eat(')')) {
        throw const FormatException('Missing )');
      }
      return v;
    }
    return _number();
  }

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