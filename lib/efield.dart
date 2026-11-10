import 'dart:math' as math;
import 'dart:ui' show Offset;

/// k * 1e-6, so charges can be given in µC and distances in metres.
const coulombK6 = 8987.5517923;

class Charge {
  Charge(this.x, this.y, this.q);
  double x, y;
  double q; // µC
}

class FieldVec {
  const FieldVec(this.ex, this.ey);
  final double ex, ey;
  double get mag => math.sqrt(ex * ex + ey * ey);
  double get angleDeg => math.atan2(ey, ex) * 180 / math.pi;
}

FieldVec fieldAt(List<Charge> cs, double x, double y, {double soft = 0}) {
  var ex = 0.0, ey = 0.0;
  for (final c in cs) {
    final dx = x - c.x, dy = y - c.y;
    final r2 = dx * dx + dy * dy + soft * soft;
    if (r2 == 0) continue;
    final k = coulombK6 * c.q / (r2 * math.sqrt(r2));
    ex += k * dx;
    ey += k * dy;
  }
  return FieldVec(ex, ey);
}

double potentialAt(List<Charge> cs, double x, double y, {double soft = 0}) {
  var v = 0.0;
  for (final c in cs) {
    final dx = x - c.x, dy = y - c.y;
    final r2 = dx * dx + dy * dy + soft * soft;
    if (r2 == 0) continue;
    v += coulombK6 * c.q / math.sqrt(r2);
  }
  return v;
}

/// 1, 2 or 5 times a power of ten, close to [raw].
double niceStep(double raw) {
  final mag = math.pow(10.0, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / mag;
  return (f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10))) * mag;
}

/// Field lines as polylines that follow the direction of E.
List<List<Offset>> fieldLines(
  List<Charge> cs, {
  required double xMin,
  required double xMax,
  required double yMin,
  required double yMax,
}) {
  final active = [
    for (final c in cs)
      if (c.q != 0) c,
  ];
  if (active.isEmpty) return [];
  final size = math.max(xMax - xMin, yMax - yMin);
  final h = size / 150;
  final soft = h * 0.2;
  final dir = active.any((c) => c.q > 0) ? 1.0 : -1.0;
  final sources = [
    for (final c in active)
      if (c.q * dir > 0) c,
  ];
  final qmax = active.map((c) => c.q.abs()).reduce(math.max);
  final margin = size * 0.25;

  bool outside(double x, double y) =>
      x < xMin - margin ||
      x > xMax + margin ||
      y < yMin - margin ||
      y > yMax + margin;

  Offset? unit(double x, double y) {
    final e = fieldAt(active, x, y, soft: soft);
    final m = e.mag;
    if (!(m > 1e-12)) return null;
    return Offset(dir * e.ex / m, dir * e.ey / m);
  }

  final out = <List<Offset>>[];
  for (final src in sources) {
    final n = math.max(6, (24 * src.q.abs() / qmax).round());
    for (var k = 0; k < n; k++) {
      final a = 2 * math.pi * (k + 0.5) / n;
      var x = src.x + math.cos(a) * h * 2;
      var y = src.y + math.sin(a) * h * 2;
      final pts = <Offset>[Offset(x, y)];
      for (var it = 0; it < 3000; it++) {
        final k1 = unit(x, y);
        if (k1 == null) break;
        final k2 = unit(x + k1.dx * h / 2, y + k1.dy * h / 2);
        if (k2 == null) break;
        final k3 = unit(x + k2.dx * h / 2, y + k2.dy * h / 2);
        if (k3 == null) break;
        final k4 = unit(x + k3.dx * h, y + k3.dy * h);
        if (k4 == null) break;
        x += h * (k1.dx + 2 * k2.dx + 2 * k3.dx + k4.dx) / 6;
        y += h * (k1.dy + 2 * k2.dy + 2 * k3.dy + k4.dy) / 6;
        pts.add(Offset(x, y));
        if (outside(x, y)) break;
        var ended = false;
        for (final c in active) {
          final dx = c.x - x, dy = c.y - y;
          if (c.q * dir < 0 && dx * dx + dy * dy < h * h * 2.25) {
            pts.add(Offset(c.x, c.y));
            ended = true;
            break;
          }
        }
        if (ended) break;
      }
      out.add(dir > 0 ? pts : pts.reversed.toList());
    }
  }
  return out;
}

class PotentialGrid {
  const PotentialGrid(
      this.xMin, this.yMin, this.dx, this.dy, this.nx, this.ny, this.v);
  final double xMin, yMin, dx, dy;
  final int nx, ny;
  final List<double> v; // (nx+1)*(ny+1), row-major
}

PotentialGrid potentialGrid(
  List<Charge> cs, {
  required double xMin,
  required double xMax,
  required double yMin,
  required double yMax,
  required int nx,
  required int ny,
}) {
  final dx = (xMax - xMin) / nx, dy = (yMax - yMin) / ny;
  final soft = math.min(dx, dy) * 0.3;
  final v = List<double>.filled((nx + 1) * (ny + 1), 0);
  for (var j = 0; j <= ny; j++) {
    for (var i = 0; i <= nx; i++) {
      v[j * (nx + 1) + i] =
          potentialAt(cs, xMin + i * dx, yMin + j * dy, soft: soft);
    }
  }
  return PotentialGrid(xMin, yMin, dx, dy, nx, ny, v);
}

/// Typical |V| in view (the median), used to pick contour levels and colours.
double referenceV(PotentialGrid g) {
  final a = [for (final x in g.v) x.abs()]..sort();
  final med = a[a.length ~/ 2];
  return med > 0 ? med : 1.0;
}

List<double> contourLevels(double vref) => [
      0.0,
      for (var k = -2; k <= 4; k++) ...[
        vref * math.pow(2.0, k),
        -vref * math.pow(2.0, k),
      ],
    ];

class ContourLine {
  const ContourLine(this.level, this.segments);
  final double level;
  final List<Offset> segments; // pairs: start, end
}

/// Marching squares.
List<ContourLine> contours(PotentialGrid g, List<double> levels) {
  final out = <ContourLine>[];
  final m = g.nx + 1;
  for (final lv in levels) {
    final segs = <Offset>[];
    for (var j = 0; j < g.ny; j++) {
      for (var i = 0; i < g.nx; i++) {
        final v00 = g.v[j * m + i];
        final v10 = g.v[j * m + i + 1];
        final v11 = g.v[(j + 1) * m + i + 1];
        final v01 = g.v[(j + 1) * m + i];
        final x0 = g.xMin + i * g.dx, x1 = x0 + g.dx;
        final y0 = g.yMin + j * g.dy, y1 = y0 + g.dy;
        final pts = <Offset>[];
        if ((v00 - lv) * (v10 - lv) < 0) {
          pts.add(Offset(x0 + (lv - v00) / (v10 - v00) * g.dx, y0));
        }
        if ((v10 - lv) * (v11 - lv) < 0) {
          pts.add(Offset(x1, y0 + (lv - v10) / (v11 - v10) * g.dy));
        }
        if ((v01 - lv) * (v11 - lv) < 0) {
          pts.add(Offset(x0 + (lv - v01) / (v11 - v01) * g.dx, y1));
        }
        if ((v00 - lv) * (v01 - lv) < 0) {
          pts.add(Offset(x0, y0 + (lv - v00) / (v01 - v00) * g.dy));
        }
        if (pts.length == 2 || pts.length == 4) segs.addAll(pts);
      }
    }
    if (segs.isNotEmpty) out.add(ContourLine(lv, segs));
  }
  return out;
}