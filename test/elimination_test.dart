import 'package:flutter_test/flutter_test.dart';
import 'package:engineering_calculator/elimination.dart';

ElimResult solveText(String t) {
  final s = parseEquations(t);
  return eliminate(s.rows, s.vars);
}

void main() {
  test('unique 2x2', () {
    final r = solveText('2x + y = 5\nx - y = 1');
    expect(r.kind, SolveKind.unique);
    expect(r.lines, ['x = 2', 'y = 1']);
  });

  test('unique 3x3', () {
    final r = solveText('x+y+z=6\n2y+5z=-4\n2x+5y-z=27');
    expect(r.kind, SolveKind.unique);
    expect(r.lines, ['x = 5', 'y = 3', 'z = -2']);
  });

  test('fractions', () {
    final r = solveText('x + 2y = 1\n3x + y = 2');
    expect(r.lines[0], 'x = 3/5  (0.6)');
    expect(r.lines[1], 'y = 1/5  (0.2)');
  });

  test('no solution', () {
    expect(solveText('x + y = 1\nx + y = 2').kind, SolveKind.none);
  });

  test('infinitely many', () {
    final r = solveText('x + y = 2\n2x + 2y = 4');
    expect(r.kind, SolveKind.infinite);
    expect(r.lines, contains('x = 2 − y'));
    expect(r.lines, contains('y = any value'));
  });

  test('matrix input', () {
    final s = parseMatrix('2 1 5\n1 -1 1');
    expect(s.rows, [
      [2.0, 1.0, 5.0],
      [1.0, -1.0, 1.0]
    ]);
    expect(s.vars, ['x', 'y']);
  });

  test('nonlinear input is rejected', () {
    expect(() => parseEquations('x^2 = 4'), throwsFormatException);
  });
}