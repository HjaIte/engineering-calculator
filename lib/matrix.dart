import 'dart:math' as math;

import 'calculator.dart';

class Rref {
  Rref(this.matrix, this.pivots, this.tol);
  final CMatrix matrix;
  final List<int> pivots;
  final double tol;
}

enum SolveKind { unique, none, many }

class SolveResult {
  SolveResult(this.kind, this.x, this.rank);
  final SolveKind kind;
  final CMatrix? x;
  final int rank;
}

/// A matrix of complex numbers (real matrices are the special case im = 0).
class CMatrix {
  CMatrix(this.rows, this.cols, [List<Complex>? values])
      : data = values ?? List<Complex>.filled(rows * cols, Complex.zero);

  factory CMatrix.identity(int n) {
    final m = CMatrix(n, n);
    for (var i = 0; i < n; i++) {
      m.set(i, i, Complex.one);
    }
    return m;
  }

  factory CMatrix.fromReal(List<List<double>> v) {
    final m = CMatrix(v.length, v.first.length);
    for (var i = 0; i < m.rows; i++) {
      for (var j = 0; j < m.cols; j++) {
        m.set(i, j, Complex(v[i][j]));
      }
    }
    return m;
  }

  final int rows, cols;
  final List<Complex> data;

  Complex at(int r, int c) => data[r * cols + c];
  void set(int r, int c, Complex v) => data[r * cols + c] = v;
  CMatrix copy() => CMatrix(rows, cols, List<Complex>.of(data));

  void _swapRows(int a, int b) {
    if (a == b) return;
    for (var j = 0; j < cols; j++) {
      final t = at(a, j);
      set(a, j, at(b, j));
      set(b, j, t);
    }
  }

  void _same(CMatrix o) {
    if (rows != o.rows || cols != o.cols) {
      throw const FormatException('A and B must have the same size');
    }
  }

  CMatrix operator +(CMatrix o) {
    _same(o);
    return CMatrix(rows, cols,
        [for (var i = 0; i < data.length; i++) data[i] + o.data[i]]);
  }

  CMatrix operator -(CMatrix o) {
    _same(o);
    return CMatrix(rows, cols,
        [for (var i = 0; i < data.length; i++) data[i] - o.data[i]]);
  }

  CMatrix operator *(CMatrix o) {
    if (cols != o.rows) {
      throw const FormatException('Columns of A must equal rows of B');
    }
    final m = CMatrix(rows, o.cols);
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < o.cols; j++) {
        var s = Complex.zero;
        for (var k = 0; k < cols; k++) {
          s = s + at(i, k) * o.at(k, j);
        }
        m.set(i, j, s);
      }
    }
    return m;
  }

  CMatrix transpose() {
    final m = CMatrix(cols, rows);
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < cols; j++) {
        m.set(j, i, at(i, j));
      }
    }
    return m;
  }

  CMatrix augment(CMatrix o) {
    if (rows != o.rows) throw const FormatException('Row counts differ');
    final m = CMatrix(rows, cols + o.cols);
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < cols; j++) {
        m.set(i, j, at(i, j));
      }
      for (var j = 0; j < o.cols; j++) {
        m.set(i, cols + j, o.at(i, j));
      }
    }
    return m;
  }

  Complex trace() {
    var s = Complex.zero;
    for (var i = 0; i < math.min(rows, cols); i++) {
      s = s + at(i, i);
    }
    return s;
  }

  double get _maxAbs {
    var m = 0.0;
    for (final v in data) {
      m = math.max(m, v.abs);
    }
    return m;
  }

  void _needSquare() {
    if (rows != cols) throw const FormatException('Matrix must be square');
  }

  Complex det() {
    _needSquare();
    final scale = math.pow(_maxAbs, rows).toDouble();
    final a = copy();
    var d = Complex.one;
    for (var c = 0; c < rows; c++) {
      var p = c;
      for (var i = c + 1; i < rows; i++) {
        if (a.at(i, c).abs > a.at(p, c).abs) p = i;
      }
      if (a.at(p, c).abs == 0) return Complex.zero;
      if (p != c) {
        a._swapRows(p, c);
        d = -d;
      }
      final piv = a.at(c, c);
      d = d * piv;
      for (var i = c + 1; i < rows; i++) {
        final f = a.at(i, c) / piv;
        for (var j = c; j < cols; j++) {
          a.set(i, j, a.at(i, j) - f * a.at(c, j));
        }
      }
    }
    return d.abs <= 1e-12 * scale ? Complex.zero : d;
  }

  /// Gauss-Jordan elimination with partial pivoting. Only the first
  /// [limitCols] columns are searched for pivots (for augmented systems).
  Rref rref({int? limitCols}) {
    final a = copy();
    final lim = limitCols ?? cols;
    final tol = 1e-10 * (_maxAbs == 0 ? 1 : _maxAbs);
    final pivots = <int>[];
    var r = 0;
    for (var c = 0; c < lim && r < rows; c++) {
      var best = r;
      for (var i = r + 1; i < rows; i++) {
        if (a.at(i, c).abs > a.at(best, c).abs) best = i;
      }
      if (a.at(best, c).abs <= tol) {
        for (var i = r; i < rows; i++) {
          a.set(i, c, Complex.zero);
        }
        continue;
      }
      a._swapRows(best, r);
      final piv = a.at(r, c);
      for (var j = 0; j < cols; j++) {
        a.set(r, j, a.at(r, j) / piv);
      }
      a.set(r, c, Complex.one);
      for (var i = 0; i < rows; i++) {
        if (i == r) continue;
        final f = a.at(i, c);
        if (f.abs == 0) continue;
        for (var j = 0; j < cols; j++) {
          a.set(i, j, a.at(i, j) - f * a.at(r, j));
        }
        a.set(i, c, Complex.zero);
      }
      pivots.add(c);
      r++;
    }
    for (var i = 0; i < a.data.length; i++) {
      if (a.data[i].abs <= tol) a.data[i] = Complex.zero;
    }
    return Rref(a, pivots, tol);
  }

  CMatrix inverse() {
    _needSquare();
    final r = augment(CMatrix.identity(rows)).rref(limitCols: cols);
    if (r.pivots.length < rows) {
      throw const FormatException('Matrix is singular (no inverse)');
    }
    final inv = CMatrix(rows, rows);
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < rows; j++) {
        inv.set(i, j, r.matrix.at(i, cols + j));
      }
    }
    return inv;
  }

  /// Solves A·X = B.
  static SolveResult solve(CMatrix a, CMatrix b) {
    if (a.rows != b.rows) {
      throw const FormatException('A and B need the same number of rows');
    }
    final aug = a.augment(b);
    final r = aug.rref(limitCols: a.cols);
    final rank = r.pivots.length;
    for (var i = rank; i < aug.rows; i++) {
      for (var j = a.cols; j < aug.cols; j++) {
        if (r.matrix.at(i, j).abs > r.tol) {
          return SolveResult(SolveKind.none, null, rank);
        }
      }
    }
    final x = CMatrix(a.cols, b.cols); // free variables are set to 0
    for (var k = 0; k < rank; k++) {
      for (var j = 0; j < b.cols; j++) {
        x.set(r.pivots[k], j, r.matrix.at(k, a.cols + j));
      }
    }
    return SolveResult(
        rank == a.cols ? SolveKind.unique : SolveKind.many, x, rank);
  }

  /// Eigenvalues: characteristic polynomial (Faddeev-LeVerrier), then its
  /// roots by the Durand-Kerner method. Repeated eigenvalues are averaged
  /// for accuracy.
  List<Complex> eigenvalues() {
    _needSquare();
    final n = rows;
    var m = CMatrix(n, n);
    final c = List<Complex>.filled(n + 1, Complex.zero);
    c[n] = Complex.one;
    for (var k = 1; k <= n; k++) {
      m = this * m;
      for (var i = 0; i < n; i++) {
        m.set(i, i, m.at(i, i) + c[n - k + 1]);
      }
      c[n - k] = -(this * m).trace() / Complex(k.toDouble());
    }

    var bound = 0.0;
    for (var k = 1; k <= n; k++) {
      bound = math.max(bound, math.pow(c[n - k].abs, 1 / k).toDouble());
    }
    if (bound < 1e-14) return List<Complex>.filled(n, Complex.zero);

    final z = [
      for (var k = 0; k < n; k++)
        Complex(bound * math.cos(2 * math.pi * k / n + 0.4),
            bound * math.sin(2 * math.pi * k / n + 0.4)),
    ];
    Complex p(Complex x) {
      var r = Complex.one;
      for (var k = n - 1; k >= 0; k--) {
        r = r * x + c[k];
      }
      return r;
    }

    for (var it = 0; it < 500; it++) {
      var change = 0.0;
      for (var k = 0; k < n; k++) {
        var den = Complex.one;
        for (var j = 0; j < n; j++) {
          if (j != k) den = den * (z[k] - z[j]);
        }
        if (den.abs == 0) {
          z[k] = z[k] + const Complex(1e-6, 1e-6);
          continue;
        }
        final step = p(z[k]) / den;
        z[k] = z[k] - step;
        change = math.max(change, step.abs);
      }
      if (change < 1e-14 * (1 + bound)) break;
    }

    // Average clusters (repeated eigenvalues).
    final used = List<bool>.filled(n, false);
    final out = <Complex>[];
    final eps = 1e-9 * (1 + bound);
    for (var i = 0; i < n; i++) {
      if (used[i]) continue;
      used[i] = true;
      var sum = z[i];
      var count = 1;
      for (var j = i + 1; j < n; j++) {
        if (!used[j] && (z[j] - z[i]).abs < 1e-5 * (1 + z[i].abs)) {
          used[j] = true;
          sum = sum + z[j];
          count++;
        }
      }
      final mean = sum / Complex(count.toDouble());
      final clean = Complex(mean.re.abs() < eps ? 0 : mean.re,
          mean.im.abs() < eps ? 0 : mean.im);
      for (var k = 0; k < count; k++) {
        out.add(clean);
      }
    }
    out.sort((p, q) => (p.re - q.re).abs() < 1e-9
        ? p.im.compareTo(q.im)
        : p.re.compareTo(q.re));
    return out;
  }
}