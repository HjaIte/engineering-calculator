part of '../calculator.dart';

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
