import 'package:flutter_test/flutter_test.dart';
import 'package:engineering_calculator/efield.dart';

void main() {
  test('point charge field and potential at 1 m', () {
    final cs = [Charge(0, 0, 1)];
    final e = fieldAt(cs, 1, 0);
    expect(e.ex, closeTo(8987.5517923, 1e-3));
    expect(e.ey, closeTo(0, 1e-9));
    expect(potentialAt(cs, 1, 0), closeTo(8987.5517923, 1e-3));
  });

  test('dipole potential is zero on the midplane', () {
    final cs = [Charge(-1, 0, 1), Charge(1, 0, -1)];
    expect(potentialAt(cs, 0, 3), closeTo(0, 1e-9));
  });

  test('field lines start at the positive charge', () {
    final cs = [Charge(-1, 0, 1), Charge(1, 0, -1)];
    final lines =
        fieldLines(cs, xMin: -5, xMax: 5, yMin: -5, yMax: 5);
    expect(lines, isNotEmpty);
    for (final l in lines) {
      expect((l.first.dx + 1).abs() < 0.5 && l.first.dy.abs() < 0.5, isTrue);
    }
  });

  test('contour of a single charge is a closed ring of segments', () {
    final cs = [Charge(0, 0, 1)];
    final g = potentialGrid(cs,
        xMin: -5, xMax: 5, yMin: -5, yMax: 5, nx: 50, ny: 50);
    final level = potentialAt(cs, 2, 0);
    final c = contours(g, [level]);
    expect(c.length, 1);
    expect(c.first.segments.length.isEven, isTrue);
    expect(c.first.segments.length, greaterThan(16));
  });
}