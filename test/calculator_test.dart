import 'package:engineering_calculator/calculator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:math' as math;
import 'package:engineering_calculator/matrix.dart';
import 'package:engineering_calculator/stats.dart';
import 'package:engineering_calculator/bitcalc.dart';
import 'package:engineering_calculator/units.dart';
import 'package:engineering_calculator/components.dart';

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

  test('factorial', () {
    expect(Calculator.evaluate('5!'), 120);
    expect(Calculator.evaluate('0!'), 1);
    expect(Calculator.evaluate('2^3!'), 64);
    expect(Calculator.evaluate('(2+1)!'), 6);
    expect(Calculator.evaluate('-3!'), -6);
    expect(() => Calculator.evaluate('(-1)!'), throwsFormatException);
    expect(() => Calculator.evaluate('2.5!'), throwsFormatException);
    expect(() => Calculator.evaluate('171!'), throwsFormatException);
  });

  test('variables and implicit multiplication', () {
    expect(Calculator.evaluate('x^2+1', vars: {'x': 3}), 10);
    expect(Calculator.evaluate('2x', vars: {'x': 4}), 8);
    expect(Calculator.evaluate('2π'), closeTo(6.283185307, 1e-9));
    expect(Calculator.evaluate('2(3+4)'), 14);
    expect(() => Calculator.evaluate('x+1'), throwsFormatException);
  });

  test('solve', () {
    expect(Calculator.solve('2x+3=7'), [closeTo(2, 1e-9)]);

    final r = Calculator.solve('x^2=4');
    expect(r.length, 2);
    expect(r[0], closeTo(-2, 1e-9));
    expect(r[1], closeTo(2, 1e-9));

    final dbl = Calculator.solve('(x-1)^2=0');
    expect(dbl.length, 1);
    expect(dbl[0], closeTo(1, 1e-6));

    expect(Calculator.solve('x^2+1=0'), isEmpty);
    expect(Calculator.solve('1÷x=0'), isEmpty);
    expect(Calculator.solve('sin(x)=0.5', degrees: true).first,
        closeTo(30, 1e-9));
    expect(() => Calculator.solve('x^2=4=5'), throwsFormatException);
    expect(() => Calculator.solve('x+='), throwsFormatException);
  });

  test('Ans and uppercase names', () {
    expect(Calculator.evaluate('Ans+1', vars: {'Ans': 4}), 5);
    expect(Calculator.evaluate('2Ans', vars: {'Ans': 4}), 8);
    expect(Calculator.evaluate('Asin(30)', degrees: true, vars: {'A': 2}),
        closeTo(1, 1e-12));
    expect(Calculator.evaluate('xsin(30)', degrees: true, vars: {'x': 4}),
        closeTo(2, 1e-12));
    expect(() => Calculator.evaluate('B+1', vars: {'A': 1}),
        throwsFormatException);
  });

  test('stored variables', () {
    expect(Calculator.evaluate('A+B', vars: {'A': 2, 'B': 3}), 5);
    expect(Calculator.evaluate('2A', vars: {'A': 2.5}), 5);
    expect(Calculator.solve('A×x=6', vars: {'A': 2}), [closeTo(3, 1e-9)]);
  });

  test('exact fractions', () {
    expect(Calculator.evaluateExact('1÷3+1÷6').toString(), '1/2');
    expect(Calculator.evaluateExact('3÷6+1÷4').toString(), '3/4');
    expect(Calculator.evaluateExact('0.1+0.2').toString(), '3/10');
    expect(Calculator.evaluateExact('(2÷3)^3').toString(), '8/27');
    expect(Calculator.evaluateExact('2^-2').toString(), '1/4');
    expect(Calculator.evaluateExact('-1÷2').toString(), '-1/2');
    expect(Calculator.evaluateExact('1÷7+1÷11').toString(), '18/77');
    expect(Calculator.evaluateExact('5!÷4!').toString(), '5');
    expect(Calculator.evaluateExact('2(1÷2)').toString(), '1');
    expect(Calculator.evaluateExact('4÷2').toString(), '2');
  });

  test('exact falls back to null', () {
    expect(Calculator.evaluateExact('sqrt(2)'), isNull);
    expect(Calculator.evaluateExact('2π'), isNull);
    expect(Calculator.evaluateExact('4^0.5'), isNull);
    expect(Calculator.evaluateExact('1÷0'), isNull);
    expect(Calculator.evaluateExact('2+'), isNull);
    expect(Calculator.evaluateExact('x+1'), isNull);
  });

    test('graph: roots, extrema, intercept', () {
    List<PlotPoint> of(List<PlotPoint> p, PointKind k) =>
        p.where((e) => e.kind == k).toList();

    final p = FunctionPlot('x^2-4').specialPoints(-10, 10);
    expect(of(p, PointKind.root).map((e) => e.x).toList(),
        [closeTo(-2, 1e-6), closeTo(2, 1e-6)]);
    expect(of(p, PointKind.min).single.x, closeTo(0, 1e-6));
    expect(of(p, PointKind.min).single.y, closeTo(-4, 1e-9));
    expect(of(p, PointKind.max), isEmpty);
    expect(of(p, PointKind.yIntercept).single.y, closeTo(-4, 1e-9));

    final s = FunctionPlot('sin(x)').specialPoints(0, 7);
    expect(of(s, PointKind.root).map((e) => e.x).toList(),
        [closeTo(0, 1e-9), closeTo(math.pi, 1e-9), closeTo(2 * math.pi, 1e-9)]);
    expect(of(s, PointKind.max).single.x, closeTo(math.pi / 2, 1e-6));
    expect(of(s, PointKind.min).single.y, closeTo(-1, 1e-9));
  });

  test('graph: touching roots and poles', () {
    final t = FunctionPlot('(x-1)^2').specialPoints(-5, 5);
    final roots = t.where((e) => e.kind == PointKind.root).toList();
    expect(roots.length, 1);
    expect(roots.single.x, closeTo(1, 1e-6));
    expect(t.any((e) => e.kind == PointKind.min), isFalse);

    // 1/x has a pole at 0 but no roots or extrema.
    final q = FunctionPlot('1÷x').specialPoints(-5, 5);
    expect(q.where((e) => e.kind != PointKind.yIntercept), isEmpty);

    expect(FunctionPlot('x+').problem(-10, 10), isNotNull);
    expect(FunctionPlot('x^2').problem(-10, 10), isNull);
  });

  test('graph: intersections', () {
    final f = FunctionPlot('x^2');
    final g = FunctionPlot('x+2', index: 1);
    final p = f.intersections(g, -10, 10);
    expect(p.map((e) => e.x).toList(), [closeTo(-1, 1e-6), closeTo(2, 1e-6)]);
    expect(p.map((e) => e.y).toList(), [closeTo(1, 1e-6), closeTo(4, 1e-6)]);
    expect(p.first.curve, 0);
    expect(p.first.other, 1);

    final s = FunctionPlot('sin(x)')
        .intersections(FunctionPlot('cos(x)', index: 1), 0, 7);
    expect(s.map((e) => e.x).toList(),
        [closeTo(math.pi / 4, 1e-6), closeTo(5 * math.pi / 4, 1e-6)]);

    // Parallel lines never meet.
    expect(FunctionPlot('x').intersections(FunctionPlot('x+1', index: 1), -10, 10),
        isEmpty);

    // Tangent: x^2 only touches the x-axis.
    final t = FunctionPlot('x^2').intersections(FunctionPlot('0', index: 1), -5, 5);
    expect(t.length, 1);
    expect(t.single.x, closeTo(0, 1e-6));
  });

  test('graph: integral', () {
    expect(FunctionPlot('x^2').integrate(0, 3), closeTo(9, 1e-9));
    expect(FunctionPlot('sin(x)').integrate(0, math.pi), closeTo(2, 1e-9));
    expect(FunctionPlot('1÷x').integrate(1, math.e), closeTo(1, 1e-9));
    expect(FunctionPlot('x').integrate(2, 0), closeTo(-2, 1e-9));
    expect(FunctionPlot('x').integrate(1, 1), 0);
    expect(() => FunctionPlot('1÷x').integrate(-1, 1), throwsFormatException);
    expect(() => FunctionPlot('sqrt(x)').integrate(-1, 1), throwsFormatException);
  });

    test('abs and exp (real)', () {
    expect(Calculator.evaluate('abs(-3)'), 3);
    expect(Calculator.evaluate('exp(1)'), closeTo(2.718281828, 1e-9));
    expect(() => Calculator.evaluate('2i'), throwsFormatException);
  });

  test('complex arithmetic', () {
    void check(String expr, double re, double im, {bool deg = false}) {
      final z = Calculator.evaluateComplex(expr, degrees: deg);
      expect(z.re, closeTo(re, 1e-9), reason: expr);
      expect(z.im, closeTo(im, 1e-9), reason: expr);
    }

    check('i^2', -1, 0);
    check('(1+2i)(3-i)', 5, 5);
    check('(3+4i)÷(1-2i)', -1, 2);
    check('sqrt(-4)', 0, 2);
    check('e^(iπ)', -1, 0);
    check('ln(-1)', 0, math.pi);
    check('abs(3+4i)', 5, 0);
    check('conj(2+3i)', 2, -3);
    check('re(2+3i)', 2, 0);
    check('im(2+3i)', 3, 0);
    check('sin(i)', 0, 1.1752011936);
    check('asin(2)', math.pi / 2, -1.3169578969);
    check('2(1+i)^2', 0, 4);
    check('5∠90', 0, 5, deg: true);
  });

  test('complex formatting', () {
    expect(Calculator.formatComplex(const Complex(3, 4)), '3+4i');
    expect(Calculator.formatComplex(const Complex(3, -1)), '3-i');
    expect(Calculator.formatComplex(const Complex(0, 2)), '2i');
    expect(Calculator.formatComplex(const Complex(0, -1)), '-i');
    expect(Calculator.formatComplex(const Complex(5, 0)), '5');
    expect(Calculator.formatComplex(const Complex(0, 0)), '0');
    expect(
        Calculator.formatComplex(const Complex(0, 5),
            polar: true, degrees: true),
        '5∠90°');
  });

  test('solve in the complex plane', () {
    final a = Calculator.solveComplex('x^2+1=0');
    expect(a.length, 2);
    expect(a[0].re, closeTo(0, 1e-9));
    expect(a[0].im, closeTo(-1, 1e-9));
    expect(a[1].im, closeTo(1, 1e-9));

    final b = Calculator.solveComplex('x^2=4');
    expect(b.map((z) => z.re).toList(), [closeTo(-2, 1e-9), closeTo(2, 1e-9)]);

    final c = Calculator.solveComplex('x^2-2x+5=0');
    expect(c.length, 2);
    expect(c[0].re, closeTo(1, 1e-9));
    expect(c[0].im.abs(), closeTo(2, 1e-9));

    expect(Calculator.solveComplex('x^3=1').length, 3);
    expect(() => Calculator.solveComplex('x+='), throwsFormatException);
  });

  test('z-plane: zeros, poles, rendering', () {
    final p = ComplexPlot('(z-1)÷(z^2+0.25)');
    final zeros = p.zeros(-3, 3, -3, 3);
    expect(zeros.length, 1);
    expect(zeros.single.re, closeTo(1, 1e-6));
    final poles = p.poles(-3, 3, -3, 3);
    expect(poles.length, 2);
    expect(poles.map((z) => z.im.abs()).toList(),
        [closeTo(0.5, 1e-6), closeTo(0.5, 1e-6)]);

    final r = renderDomainColoring(const DomainJob(
      expression: 'z^2-1',
      degrees: false,
      vars: {},
      xMin: -2,
      xMax: 2,
      yMin: -2,
      yMax: 2,
      width: 8,
      height: 8,
    ));
    expect(r.error, isNull);
    expect(r.pixels.length, 8 * 8 * 4);
    expect(r.zeros.length, 2);
    expect(ComplexPlot('z+').problem(-2, 2, -2, 2), isNotNull);
  });

  test('SI prefixes', () {
    expect(Calculator.evaluate('4.7k'), closeTo(4700, 1e-9));
    expect(Calculator.evaluate('2m+3µ'), closeTo(0.002003, 1e-12));
    expect(Calculator.evaluate('1M÷1k'), closeTo(1000, 1e-9));
    expect(Calculator.evaluate('2π'), closeTo(6.283185307, 1e-9));
    expect(Calculator.evaluateComplex('3k').re, closeTo(3000, 1e-9));
    expect(Calculator.evaluateExact('1÷4k').toString(), '1/4000');
    expect(Calculator.formatSI(4700), '4.7k');
    expect(Calculator.formatSI(0.0033), '3.3m');
    expect(Calculator.formatSI(2.2e-6), '2.2µ');
    expect(Calculator.formatSI(999999.9), '1M');
    expect(Calculator.formatSI(5), '5');
  });

  test('parallel operator', () {
    expect(Calculator.evaluate('10∥10'), 5);
    expect(Calculator.evaluate('4.7k∥10k'), closeTo(3197.278911, 1e-5));
    expect(Calculator.evaluate('0∥5'), 0);
    expect(() => Calculator.evaluate('5∥-5'), throwsFormatException);
    expect(Calculator.evaluateExact('(1÷2)∥(1÷2)').toString(), '1/4');
    expect(Calculator.evaluateComplex('1∥i').abs, closeTo(0.70710678, 1e-6));
  });

    test('derivative', () {
    expect(FunctionPlot('x^2').derivative(3), closeTo(6, 1e-7));
    expect(FunctionPlot('sin(x)').derivative(0), closeTo(1, 1e-9));
    expect(FunctionPlot('1÷x').derivative(2), closeTo(-0.25, 1e-8));
    // Undefined nearby: sqrt(x) is NaN for negative x.
    expect(FunctionPlot('sqrt(x)').derivative(-5).isNaN, isTrue);
  });

    test('frequency response', () {
    final lp = FrequencyResponse('1÷(1+s)', discrete: false);
    final pts = lp.sample(0.01, 100);
    expect(pts.first.db, closeTo(0, 0.01));
    final c = FrequencyResponse.crossings(pts, -3.0103);
    expect(c.single.w, closeTo(1, 0.01));
    expect(c.single.phase, closeTo(-45, 0.5));

    final so = FrequencyResponse('1÷(s^2+s+1)', discrete: false)
        .sample(0.01, 100);
    expect(so.last.phase, closeTo(-180, 1));

    final ma = FrequencyResponse('(1+z^-1)÷2', discrete: true);
    final dp = ma.sample(0, math.pi, log: false);
    final k = FrequencyResponse.crossings(dp, -3.0103, log: false);
    expect(k.single.w, closeTo(math.pi / 2, 0.01));

    expect(FrequencyResponse('s+', discrete: false).problem(0.01, 100),
        isNotNull);
  });

  test('matrices', () {
    final a = CMatrix.fromReal([[1, 2], [3, 4]]);
    expect(a.det().re, closeTo(-2, 1e-9));
    expect((a * a).at(0, 0).re, closeTo(7, 1e-9));
    expect(a.transpose().at(0, 1).re, 3);
    expect(() => a * CMatrix(3, 1), throwsFormatException);

    final inv = CMatrix.fromReal([[4, 7], [2, 6]]).inverse();
    expect(inv.at(0, 0).re, closeTo(0.6, 1e-9));
    expect(inv.at(0, 1).re, closeTo(-0.7, 1e-9));
    expect(inv.at(1, 0).re, closeTo(-0.2, 1e-9));
    expect(inv.at(1, 1).re, closeTo(0.4, 1e-9));

    final sing = CMatrix.fromReal([[1, 2], [2, 4]]);
    expect(() => sing.inverse(), throwsFormatException);
    expect(sing.rref().pivots.length, 1);

    final ci = CMatrix(2, 2, [Complex.i, Complex.zero, Complex.zero, Complex.i]);
    expect(ci.det().re, closeTo(-1, 1e-9));
  });

  test('linear systems', () {
    final s = CMatrix.solve(CMatrix.fromReal([[2, 1], [1, 3]]),
        CMatrix.fromReal([[3], [5]]));
    expect(s.kind, SolveKind.unique);
    expect(s.x!.at(0, 0).re, closeTo(0.8, 1e-9));
    expect(s.x!.at(1, 0).re, closeTo(1.4, 1e-9));

    final ones = CMatrix.fromReal([[1, 1], [1, 1]]);
    expect(CMatrix.solve(ones, CMatrix.fromReal([[1], [2]])).kind,
        SolveKind.none);
    expect(CMatrix.solve(ones, CMatrix.fromReal([[2], [2]])).kind,
        SolveKind.many);
  });

  test('eigenvalues', () {
    final e1 = CMatrix.fromReal([[2, 0], [0, 3]]).eigenvalues();
    expect(e1.map((z) => z.re).toList(), [closeTo(2, 1e-8), closeTo(3, 1e-8)]);

    final e2 = CMatrix.fromReal([[0, -1], [1, 0]]).eigenvalues();
    expect(e2.map((z) => z.im).toList(), [closeTo(-1, 1e-8), closeTo(1, 1e-8)]);

    final e3 = CMatrix.fromReal([[1, 2], [3, 4]]).eigenvalues();
    expect(e3[0].re, closeTo((5 - math.sqrt(33)) / 2, 1e-8));
    expect(e3[1].re, closeTo((5 + math.sqrt(33)) / 2, 1e-8));
  });

    test('calculus functions', () {
    expect(Calculator.evaluate('sum(x,1,100)'), 5050);
    expect(Calculator.evaluate('prod(x,1,5)'), 120);
    expect(Calculator.evaluate('sum(x^2,1,3)+1'), 15);
    expect(Calculator.evaluate('2sum(x,1,3)'), 12);
    expect(Calculator.evaluate('sum(x,5,1)'), 0);
    expect(Calculator.evaluate('integ(x^2,0,3)'), closeTo(9, 1e-9));
    expect(Calculator.evaluate('integ(sin(x),0,π)'), closeTo(2, 1e-9));
    expect(Calculator.evaluate('integ(A×x,0,2)', vars: {'A': 3}),
        closeTo(6, 1e-9));
    expect(Calculator.evaluate('diff(x^2,3)'), closeTo(6, 1e-7));
    expect(Calculator.evaluate('diff(sin(x),0)'), closeTo(1, 1e-9));
    expect(() => Calculator.evaluate('sum(x,1,2.5)'), throwsFormatException);
    expect(() => Calculator.evaluate('integ(1÷x,0,1)'), throwsFormatException);
    expect(() => Calculator.evaluate('diff(x)'), throwsFormatException);
  });

  test('statistics', () {
    final s = Stats.of([2, 4, 4, 4, 5, 5, 7, 9]);
    expect(s.n, 8);
    expect(s.mean, 5);
    expect(s.median, 4.5);
    expect(s.popStdev, closeTo(2, 1e-12));
    expect(s.stdev, closeTo(math.sqrt(32 / 7), 1e-12));
    expect(s.q1, 4);
    expect(s.q3, 6);
    expect(s.modes, [4]);
    expect(Stats.of([1, 2, 3]).modes, isEmpty);
    expect(() => Stats.of([]), throwsFormatException);

    final f = linearFit([1, 2, 3, 4], [3, 5, 7, 9]);
    expect(f.slope, closeTo(2, 1e-12));
    expect(f.intercept, closeTo(1, 1e-12));
    expect(f.r, closeTo(1, 1e-12));
    expect(() => linearFit([1, 2], [1]), throwsFormatException);
    expect(() => linearFit([1, 1], [1, 2]), throwsFormatException);

    expect(parseNumberList('1, 2 3\n4.7k'), [1, 2, 3, 4700]);
    expect(parseNumberList('1 + 2; 5'), [3, 5]);
    expect(() => parseNumberList('1, abc'), throwsFormatException);
  });

  test('programmer calculator', () {
    const u8 = BitCalc(bits: 8, signed: false);
    expect(u8.evaluate('0xFF & 0x0F'), BigInt.from(15));
    expect(u8.evaluate('1 << 7'), BigInt.from(128));
    expect(u8.evaluate('255 + 1'), BigInt.zero);
    expect(u8.evaluate('~0'), BigInt.from(255));

    const s8 = BitCalc(bits: 8, signed: true);
    expect(s8.evaluate('127 + 1'), BigInt.from(-128));
    expect(s8.evaluate('0xFF'), BigInt.from(-1));
    expect(s8.evaluate('-8 >> 1'), BigInt.from(-4));

    const c = BitCalc();
    expect(c.evaluate('0b1010 ^ 0b0110'), BigInt.from(12));
    expect(c.evaluate('1 + 2 << 1'), BigInt.from(6));
    expect(c.evaluate('6 & 3 | 8'), BigInt.from(10));
    expect(c.evaluate('10 % 4'), BigInt.from(2));
    expect(c.evaluate('-7 / 2'), BigInt.from(-3));
    expect(c.evaluate('0xFFFF_FFFF'), BigInt.from(-1));
    expect(() => c.evaluate('7 / 0'), throwsFormatException);
    expect(() => c.evaluate('0x'), throwsFormatException);
    expect(() => c.evaluate('12G'), throwsFormatException);

    expect(const BitCalc(bits: 16).hex(BigInt.from(255)), '00FF');
    expect(const BitCalc(bits: 8).bin(BigInt.from(5)), '0000 0101');
    expect(const BitCalc(bits: 8).asSigned(BigInt.from(200)), BigInt.from(-56));
  });

  test('unit conversion', () {
    double conv(String cat, double x, String from, String to) {
      final c = unitCategories.firstWhere((c) => c.name == cat);
      final f = c.units.indexWhere((u) => u.symbol == from);
      final t = c.units.indexWhere((u) => u.symbol == to);
      return c.convert(x, f, t);
    }

    expect(conv('Length', 1, 'mi', 'm'), closeTo(1609.344, 1e-9));
    expect(conv('Temperature', 100, '°C', '°F'), closeTo(212, 1e-9));
    expect(conv('Temperature', 0, 'K', '°C'), closeTo(-273.15, 1e-9));
    expect(conv('Power', 0, 'dBm', 'mW'), closeTo(1, 1e-9));
    expect(conv('Power', 30, 'dBm', 'W'), closeTo(1, 1e-9));
    expect(conv('Ratio', 20, 'dB', 'V/V'), closeTo(10, 1e-9));
    expect(conv('Voltage', 1, 'V', 'dBV'), closeTo(0, 1e-12));
    expect(conv('Voltage', 1, 'V', 'dBµV'), closeTo(120, 1e-9));
    expect(conv('Wire diameter', 10, 'AWG', 'mm'), closeTo(2.588, 0.001));
    expect(conv('Frequency', 1000, 'Hz', 'rad/s'), closeTo(6283.185307, 1e-5));
    expect(conv('Angle', 180, '°', 'rad'), closeTo(math.pi, 1e-12));
    expect(conv('Power', -1, 'W', 'dBm').isNaN, isTrue);
  });

  test('E series', () {
    var n = nearestE(4800, ESeries.e12);
    expect(n.below, 4700);
    expect(n.above, 5600);
    expect(n.closest(4800), 4700);

    n = nearestE(1000, ESeries.e24);
    expect(n.below, 1000);
    expect(n.above, 1000);

    n = nearestE(4800, ESeries.e96);
    expect(n.below, 4750);
    expect(n.above, 4870);

    n = nearestE(0.047, ESeries.e12);
    expect(n.below, 0.047);

    expect(eMantissas(ESeries.e48).length, 48);
    expect(eMantissas(ESeries.e96).length, 96);
    expect(eMantissas(ESeries.e96), containsAll([1.02, 4.75, 9.76]));
    expect(() => nearestE(-1, ESeries.e12), throwsFormatException);
  });

  test('resistor colour code', () {
    final b = bandsFor(4700, digitCount: 2);
    expect(b.digits, [4, 7]);
    expect(b.mult, 2);
    expect(bandsFor(4.7, digitCount: 2).mult, 10);
    expect(bandsFor(0.47, digitCount: 2).mult, 11);
    final f = bandsFor(1.5e6, digitCount: 3);
    expect(f.digits, [1, 5, 0]);
    expect(f.mult, 4);
    expect(ohmsFromBands([4, 7], 2), closeTo(4700, 1e-9));
    expect(ohmsFromBands([4, 7], 10), closeTo(4.7, 1e-9));
    expect(() => bandsFor(1e12, digitCount: 2), throwsFormatException);
  });

  test('circuit tools', () {
    CircuitTool t(String n) => circuitTools.firstWhere((x) => x.name == n);
    expect(t('Voltage divider').compute([5, 10000, 10000]).first.value,
        closeTo(2.5, 1e-12));
    final led = t('LED resistor').compute([5, 2, 0.02]);
    expect(led[0].value, closeTo(150, 1e-9));
    expect(led[2].value, 150);
    final rc = t('RC filter').compute([1000, 100e-9]);
    expect(rc[0].value, closeTo(1e-4, 1e-15));
    expect(rc[1].value, closeTo(1591.549, 1e-3));
    final lc = t('LC resonance').compute([10e-6, 100e-9]);
    expect(lc[0].value, closeTo(159154.9, 0.1));
    final par = t('Series / parallel').compute([1000, 1000]);
    expect(par[1].value, closeTo(500, 1e-9));
  });

}