part of '../calculator.dart';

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
    return Complex(e >= 0 ? v * math.pow(10.0, e) : v / math.pow(10.0, -e));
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
