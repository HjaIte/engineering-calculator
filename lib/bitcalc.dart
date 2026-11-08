/// Integer calculator with a fixed word size (two's complement).
class BitCalc {
  const BitCalc({this.bits = 32, this.signed = true});

  final int bits;
  final bool signed;

  BigInt get _mod => BigInt.one << bits;
  BigInt get mask => _mod - BigInt.one;
  BigInt get _half => BigInt.one << (bits - 1);

  /// Wraps [v] into the word size.
  BigInt wrap(BigInt v) {
    final u = v & mask;
    return (signed && u >= _half) ? u - _mod : u;
  }

  /// The raw bit pattern, 0 .. 2^bits - 1.
  BigInt pattern(BigInt v) => v & mask;

  BigInt asSigned(BigInt v) {
    final u = pattern(v);
    return u >= _half ? u - _mod : u;
  }

  BigInt evaluate(String input) => _BitParser(input, this).parse();

  String hex(BigInt v) =>
      pattern(v).toRadixString(16).toUpperCase().padLeft(bits ~/ 4, '0');

  String oct(BigInt v) => pattern(v).toRadixString(8);

  String bin(BigInt v) {
    final s = pattern(v).toRadixString(2).padLeft(bits, '0');
    return [for (var i = 0; i < s.length; i += 4) s.substring(i, i + 4)]
        .join(' ');
  }
}

class _BitParser {
  _BitParser(this.s, this.calc);

  final String s;
  final BitCalc calc;
  int pos = 0;

  BigInt w(BigInt v) => calc.wrap(v);

  BigInt parse() {
    final v = _or();
    _skip();
    if (pos < s.length) throw FormatException('Unexpected "${s[pos]}"');
    return v;
  }

  BigInt _or() {
    var v = _xor();
    while (_eatStr('|')) {
      v = w(v | _xor());
    }
    return v;
  }

  BigInt _xor() {
    var v = _and();
    while (_eatStr('^')) {
      v = w(v ^ _and());
    }
    return v;
  }

  BigInt _and() {
    var v = _shift();
    while (_eatStr('&')) {
      v = w(v & _shift());
    }
    return v;
  }

  BigInt _shift() {
    var v = _add();
    while (true) {
      if (_eatStr('<<')) {
        v = w(v << _count(_add()));
      } else if (_eatStr('>>')) {
        v = w(v >> _count(_add()));
      } else {
        return v;
      }
    }
  }

  int _count(BigInt n) {
    if (n.isNegative || n > BigInt.from(4096)) {
      throw const FormatException('Bad shift count');
    }
    return n.toInt();
  }

  BigInt _add() {
    var v = _mul();
    while (true) {
      if (_eatStr('+')) {
        v = w(v + _mul());
      } else if (_eatStr('-')) {
        v = w(v - _mul());
      } else {
        return v;
      }
    }
  }

  BigInt _mul() {
    var v = _unary();
    while (true) {
      if (_eatStr('*')) {
        v = w(v * _unary());
      } else if (_eatStr('/')) {
        final d = _unary();
        if (d == BigInt.zero) {
          throw const FormatException('Cannot divide by zero');
        }
        v = w(v ~/ d); // truncates toward zero
      } else if (_eatStr('%')) {
        final d = _unary();
        if (d == BigInt.zero) {
          throw const FormatException('Cannot divide by zero');
        }
        v = w(v.remainder(d));
      } else {
        return v;
      }
    }
  }

  BigInt _unary() {
    if (_eatStr('-')) return w(-_unary());
    if (_eatStr('+')) return _unary();
    if (_eatStr('~')) return w(~_unary());
    return _primary();
  }

  BigInt _primary() {
    if (_eatStr('(')) {
      final v = _or();
      if (!_eatStr(')')) throw const FormatException('Missing )');
      return v;
    }
    return _number();
  }

  BigInt _number() {
    _skip();
    final start = pos;
    var radix = 10;
    if (s.startsWith('0x', pos) || s.startsWith('0X', pos)) {
      radix = 16;
      pos += 2;
    } else if (s.startsWith('0b', pos) || s.startsWith('0B', pos)) {
      radix = 2;
      pos += 2;
    } else if (s.startsWith('0o', pos) || s.startsWith('0O', pos)) {
      radix = 8;
      pos += 2;
    }
    final digitsStart = pos;
    while (pos < s.length &&
        (_isDigit(s.codeUnitAt(pos), radix) || s[pos] == '_')) {
      pos++;
    }
    final digits = s.substring(digitsStart, pos).replaceAll('_', '');
    if (digits.isEmpty) {
      throw FormatException(radix == 10
          ? 'Invalid expression'
          : 'Digits missing after ${s.substring(start, digitsStart)}');
    }
    return w(BigInt.parse(digits, radix: radix));
  }

  bool _isDigit(int c, int radix) {
    int v;
    if (c >= 48 && c <= 57) {
      v = c - 48;
    } else if (c >= 97 && c <= 102) {
      v = c - 87;
    } else if (c >= 65 && c <= 70) {
      v = c - 55;
    } else {
      return false;
    }
    return v < radix;
  }

  bool _eatStr(String t) {
    _skip();
    if (s.startsWith(t, pos)) {
      pos += t.length;
      return true;
    }
    return false;
  }

  void _skip() {
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }
  }
}