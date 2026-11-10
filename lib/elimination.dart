import 'calculator.dart';

enum SolveKind { unique, none, infinite }

class ElimStep {
  const ElimStep(this.title, this.matrix);
  final String title;
  final List<List<double>> matrix;
}

class ElimResult {
  const ElimResult({
    required this.vars,
    required this.steps,
    required this.kind,
    required this.lines,
    required this.rank,
  });
  final List<String> vars;
  final List<ElimStep> steps;
  final SolveKind kind;
  final List<String> lines;
  final int rank;
}

class LinearSystem {
  const LinearSystem(this.vars, this.rows);
  final List<String> vars;
  final List<List<double>> rows; // coefficients..., constant
}

/// 0.6 -> "3/5", 2.0 -> "2", otherwise a rounded decimal.
String fmtNum(double v) {
  if (!v.isFinite) return '?';
  final a = v.abs();
  if (a < 1e-12) return '0';
  if (a >= 1e9) return Calculator.format(v);
  final r = v.roundToDouble();
  if ((v - r).abs() < 1e-9) return r.toInt().toString();
  var h0 = 0, h1 = 1, k0 = 1, k1 = 0;
  var x = a;
  for (var i = 0; i < 16; i++) {
    final ai = x.floor();
    final h2 = ai * h1 + h0;
    final k2 = ai * k1 + k0;
    h0 = h1;
    h1 = h2;
    k0 = k1;
    k1 = k2;
    if (k1 > 1000) break;
    if ((a - h1 / k1).abs() < 1e-9 * (1 + a)) {
      return '${v < 0 ? '-' : ''}$h1/$k1';
    }
    final fr = x - ai;
    if (fr < 1e-12) break;
    x = 1 / fr;
  }
  return Calculator.format(double.parse(v.toStringAsPrecision(10)));
}

String _combo(int r, double f, int s) {
  final k = f.abs();
  final c = (k - 1).abs() < 1e-12 ? '' : '${fmtNum(k)}·';
  return 'R${r + 1} ← R${r + 1} ${f < 0 ? '+' : '−'} ${c}R${s + 1}';
}

String _lin(double c, List<(double, String)> terms) {
  final b = StringBuffer();
  var first = true;
  if (c.abs() > 1e-12) {
    b.write(fmtNum(c));
    first = false;
  }
  for (final (a, name) in terms) {
    if (a.abs() < 1e-12) continue;
    final mag = a.abs();
    final coef = (mag - 1).abs() < 1e-12 ? '' : '${fmtNum(mag)}·';
    if (first) {
      b.write('${a < 0 ? '−' : ''}$coef$name');
      first = false;
    } else {
      b.write(' ${a < 0 ? '−' : '+'} $coef$name');
    }
  }
  return first ? '0' : b.toString();
}

String _assign(String name, double v) {
  final f = fmtNum(v);
  if (!f.contains('/')) return '$name = $f';
  final dec = Calculator.format(double.parse(v.toStringAsPrecision(8)));
  return '$name = $f  ($dec)';
}

/// Gauss-Jordan elimination on an augmented matrix (last column = constants).
ElimResult eliminate(List<List<double>> input, List<String> vars) {
  if (input.isEmpty) throw const FormatException('Enter at least one equation');
  const eps = 1e-9;
  final nv = vars.length;
  final m = [for (final r in input) List<double>.of(r)];
  final rows = m.length;
  final steps = <ElimStep>[];

  void clean() {
    for (final r in m) {
      for (var j = 0; j < r.length; j++) {
        if (r[j].abs() < 1e-12) r[j] = 0.0;
      }
    }
  }

  void snap(String t) =>
      steps.add(ElimStep(t, [for (final r in m) List<double>.of(r)]));

  snap('Augmented matrix');

  // Forward phase.
  final pivots = <int>[];
  var row = 0;
  for (var col = 0; col < nv && row < rows; col++) {
    var p = -1;
    for (var r = row; r < rows; r++) {
      if (m[r][col].abs() > eps) {
        p = r;
        break;
      }
    }
    if (p < 0) continue;
    if (p != row) {
      final t = m[p];
      m[p] = m[row];
      m[row] = t;
      snap('R${row + 1} ↔ R${p + 1}');
    }
    for (var r = row + 1; r < rows; r++) {
      final f = m[r][col] / m[row][col];
      if (f.abs() < 1e-12) continue;
      for (var j = col; j <= nv; j++) {
        m[r][j] -= f * m[row][j];
      }
      m[r][col] = 0.0;
      clean();
      snap(_combo(r, f, row));
    }
    pivots.add(col);
    row++;
  }
  snap('Row echelon form');

  // Backward phase.
  for (var i = pivots.length - 1; i >= 0; i--) {
    final col = pivots[i];
    final p = m[i][col];
    if ((p - 1).abs() > 1e-12) {
      for (var j = 0; j <= nv; j++) {
        m[i][j] /= p;
      }
      m[i][col] = 1.0;
      clean();
      snap('R${i + 1} ← R${i + 1} ÷ ${p < 0 ? '(${fmtNum(p)})' : fmtNum(p)}');
    }
    for (var r = 0; r < i; r++) {
      final f = m[r][col];
      if (f.abs() < 1e-12) continue;
      for (var j = 0; j <= nv; j++) {
        m[r][j] -= f * m[i][j];
      }
      m[r][col] = 0.0;
      clean();
      snap(_combo(r, f, i));
    }
  }
  snap('Reduced row echelon form');

  // Result.
  final lines = <String>[];
  SolveKind kind;
  int? bad;
  for (var r = pivots.length; r < rows; r++) {
    if (m[r][nv].abs() > eps) {
      bad = r;
      break;
    }
  }
  if (bad != null) {
    kind = SolveKind.none;
    lines.add('Row ${bad + 1} reads 0 = ${fmtNum(m[bad][nv])}, which is impossible.');
  } else if (pivots.length == nv) {
    kind = SolveKind.unique;
    for (var i = 0; i < nv; i++) {
      lines.add(_assign(vars[i], m[i][nv]));
    }
  } else {
    kind = SolveKind.infinite;
    final free = [
      for (var c = 0; c < nv; c++)
        if (!pivots.contains(c)) c,
    ];
    for (var i = 0; i < pivots.length; i++) {
      final terms = <(double, String)>[
        for (final j in free) (-m[i][j], vars[j]),
      ];
      lines.add('${vars[pivots[i]]} = ${_lin(m[i][nv], terms)}');
    }
    for (final j in free) {
      lines.add('${vars[j]} = any value');
    }
  }
  return ElimResult(
    vars: vars,
    steps: steps,
    kind: kind,
    lines: lines,
    rank: pivots.length,
  );
}

// ------------------------------------------------------------------ parsing

List<String> _terms(String s) {
  final out = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '(') {
      depth++;
    } else if (c == ')') {
      depth--;
    } else if ((c == '+' || c == '-') && depth == 0 && i > start) {
      final p = s[i - 1];
      if (p != '*' && p != '/' && p != '^') {
        out.add(s.substring(start, i));
        start = i;
      }
    }
  }
  out.add(s.substring(start));
  return out;
}

/// Adds sign*coefficient of each variable to [coef]; returns the constants.
double _side(
    String s, double sign, Map<String, double> coef, List<String> order) {
  var constant = 0.0;
  for (var t in _terms(s)) {
    if (t.startsWith('+')) t = t.substring(1);
    try {
      if (t.isEmpty) throw const FormatException('empty');
      final letters = RegExp(r'[a-zA-Z]').allMatches(t).toList();
      if (letters.isEmpty) {
        constant += Calculator.evaluate(t);
        continue;
      }
      if (letters.length > 1) throw const FormatException('nonlinear');
      final name = letters.first.group(0)!;
      var rem = t.replaceFirst(name, '');
      if (rem.endsWith('*')) rem = rem.substring(0, rem.length - 1);
      if (rem.startsWith('*')) rem = rem.substring(1);
      double a;
      if (rem.isEmpty) {
        a = 1;
      } else if (rem == '-') {
        a = -1;
      } else if (rem.startsWith('/')) {
        a = Calculator.evaluate('1$rem');
      } else if (rem.startsWith('-/')) {
        a = Calculator.evaluate('-1${rem.substring(1)}');
      } else {
        a = Calculator.evaluate(rem);
      }
      coef[name] = (coef[name] ?? 0) + sign * a;
      if (!order.contains(name)) order.add(name);
    } catch (_) {
      throw FormatException(
          'Cannot read "$t". Use linear terms like 2x, -y or (1/2)z.');
    }
  }
  return constant;
}

/// "2x + y = 5, x - y = 1" (separate equations with a newline, comma or ;).
LinearSystem parseEquations(String text) {
  final lines = text
      .replaceAll('−', '-')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .split(RegExp(r'[\n;,]'))
      .map((s) => s.replaceAll(RegExp(r'\s+'), ''))
      .where((s) => s.isNotEmpty)
      .toList();
  if (lines.isEmpty) throw const FormatException('Enter at least one equation');
  if (lines.length > 10) throw const FormatException('At most 10 equations');
  final order = <String>[];
  final eqs = <(Map<String, double>, double)>[];
  for (final l in lines) {
    final parts = l.split('=');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      throw FormatException('Each equation needs exactly one "=": $l');
    }
    final coef = <String, double>{};
    final cl = _side(parts[0], 1, coef, order);
    final cr = _side(parts[1], -1, coef, order);
    eqs.add((coef, cr - cl));
  }
  if (order.isEmpty) throw const FormatException('No variables found');
  if (order.length > 8) throw const FormatException('At most 8 variables');
  final rows = [
    for (final (coef, k) in eqs) [for (final v in order) coef[v] ?? 0.0, k],
  ];
  return LinearSystem(order, rows);
}

/// Augmented matrix: one row per line, numbers separated by spaces or commas.
LinearSystem parseMatrix(String text) {
  final lines = text
      .replaceAll('−', '-')
      .split(RegExp(r'[\n;]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (lines.isEmpty) throw const FormatException('Enter a matrix');
  if (lines.length > 10) throw const FormatException('At most 10 rows');
  final rows = <List<double>>[];
  for (final l in lines) {
    final tokens =
        l.split(RegExp(r'[\s,]+')).where((s) => s.isNotEmpty).toList();
    try {
      rows.add([for (final t in tokens) Calculator.evaluate(t)]);
    } catch (_) {
      throw FormatException('Cannot read row "$l"');
    }
  }
  final w = rows.first.length;
  if (w < 2) throw const FormatException('Need at least 2 columns');
  if (w > 9) throw const FormatException('At most 8 variables');
  if (rows.any((r) => r.length != w)) {
    throw const FormatException('All rows need the same number of entries');
  }
  final n = w - 1;
  final names = n <= 3
      ? ['x', 'y', 'z'].sublist(0, n)
      : [for (var i = 1; i <= n; i++) 'x$i'];
  return LinearSystem(names, rows);
}