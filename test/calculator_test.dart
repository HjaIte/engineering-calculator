import 'package:engineering_calculator/calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('basic arithmetic', () {
    expect(Calculator.evaluate('2+3'), 5);
    expect(Calculator.evaluate('10-4'), 6);
    expect(Calculator.evaluate('6×7'), 42);
    expect(Calculator.evaluate('9÷3'), 3);
  });

  test('operator precedence', () {
    expect(Calculator.evaluate('2+3×4'), 14);
  });

  test('parentheses', () {
    expect(Calculator.evaluate('(2+3)×4'), 20);
  });

  test('unary minus and powers', () {
    expect(Calculator.evaluate('-2^2'), -4);
    expect(Calculator.evaluate('2^-1'), 0.5);
  });

  test('floating point noise is hidden', () {
    expect(Calculator.format(Calculator.evaluate('0.1+0.2')), '0.3');
  });

  test('errors throw FormatException', () {
    expect(() => Calculator.evaluate('1÷0'), throwsFormatException);
    expect(() => Calculator.evaluate('2+'), throwsFormatException);
    expect(() => Calculator.evaluate('(2+3'), throwsFormatException);
  });

    test('functions', () {
    expect(Calculator.evaluate('2^3'), 8);
    expect(Calculator.evaluate('sqrt(16)'), 4);
    expect(Calculator.evaluate('ln(1)'), 0);
    expect(Calculator.evaluate('cos(0)'), 1);
    expect(Calculator.evaluate('sin(30)', degrees: true), closeTo(0.5, 1e-12));
    expect(() => Calculator.evaluate('sqrt(-1)'), throwsFormatException);
    expect(() => Calculator.evaluate('ln(0)'), throwsFormatException);
  });

  test('engineering format', () {
    expect(Calculator.formatEngineering(12345.678), '12.3457×10³');
    expect(Calculator.formatEngineering(0.00123), '1.23×10⁻³');
    expect(Calculator.formatEngineering(999999.9), '1×10⁶');
    expect(Calculator.formatEngineering(1000), '1×10³');
    expect(Calculator.formatEngineering(5), '5');
  });

  test('fractions', () {
    expect(Calculator.toFraction('1÷3', 1 / 3), '1/3');
    expect(Calculator.toFraction('3÷6+1÷4', 0.75), '3/4');
    expect(Calculator.toFraction('2+3', 5), null);
    expect(Calculator.toFraction('sqrt(2)÷2', 0.7071067811865476), null);
  });
    test('inverse trig', () {
    expect(Calculator.evaluate('asin(1)', degrees: true), closeTo(90, 1e-9));
    expect(Calculator.evaluate('acos(0)', degrees: true), closeTo(90, 1e-9));
    expect(Calculator.evaluate('atan(1)', degrees: true), closeTo(45, 1e-9));
    expect(Calculator.evaluate('atan(1)'), closeTo(0.7853981634, 1e-9));
    expect(() => Calculator.evaluate('asin(2)'), throwsFormatException);
    expect(() => Calculator.evaluate('acos(-2)'), throwsFormatException);
  });

  test('×10^ entry', () {
    expect(Calculator.evaluate('5×10^3'), 5000);
    expect(Calculator.evaluate('2.5×10^-3'), closeTo(0.0025, 1e-15));
  });
}