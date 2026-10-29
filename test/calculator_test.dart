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
}