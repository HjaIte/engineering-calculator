import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'calculator.dart';
import 'elimination.dart' as g;
import 'matrix.dart';

class _MatInput {
  _MatInput(List<List<String>> init)
      : ctrls = [
          for (final r in init)
            [for (final t in r) TextEditingController(text: t)],
        ];

  final List<List<TextEditingController>> ctrls;

  int get rows => ctrls.length;
  int get cols => ctrls.isEmpty ? 0 : ctrls.first.length;

  /// Returns the controllers that were removed (to be disposed later).
  List<TextEditingController> resize(int r, int c) {
    final removed = <TextEditingController>[];
    while (ctrls.length > r) {
      removed.addAll(ctrls.removeLast());
    }
    while (ctrls.length < r) {
      ctrls.add([]);
    }
    for (final row in ctrls) {
      while (row.length > c) {
        removed.add(row.removeLast());
      }
      while (row.length < c) {
        row.add(TextEditingController(text: '0'));
      }
    }
    return removed;
  }

  CMatrix toMatrix(String name, Map<String, double> vars) {
    final m = CMatrix(rows, cols);
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < cols; j++) {
        final t = ctrls[i][j].text.trim();
        try {
          m.set(
              i,
              j,
              t.isEmpty
                  ? Complex.zero
                  : Calculator.evaluateComplex(t, vars: vars));
        } on FormatException catch (e) {
          throw FormatException('$name[${i + 1},${j + 1}]: ${e.message}');
        }
      }
    }
    return m;
  }

  void dispose() {
    for (final row in ctrls) {
      for (final c in row) {
        c.dispose();
      }
    }
  }
}

class _Out {
  const _Out({this.text, this.matrix, this.steps});
  final String? text;
  final CMatrix? matrix;
  final g.ElimResult? steps;
}

class MatrixScreen extends StatefulWidget {
  const MatrixScreen({super.key, this.vars = const {}});

  final Map<String, double> vars;

  @override
  State<MatrixScreen> createState() => _MatrixScreenState();
}

class _MatrixScreenState extends State<MatrixScreen> {
  final _a = _MatInput([
    ['2', '1'],
    ['1', '3'],
  ]);
  final _b = _MatInput([
    ['3'],
    ['5'],
  ]);
  String? _title;
  _Out? _out;
  String? _error;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _resize(_MatInput m, int r, int c) {
    final removed = m.resize(r, c);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final x in removed) {
        x.dispose();
      }
    });
  }

  double _r(double v) =>
      v.abs() < 1e-12 ? 0.0 : double.parse(v.toStringAsPrecision(8));

  String _fmt(Complex z) =>
      Calculator.formatComplex(Complex(_r(z.re), _r(z.im)));

  void _run(String title, _Out Function(CMatrix a, CMatrix b) f,
      {bool needsB = false}) {
    try {
      final a = _a.toMatrix('A', widget.vars);
      final b = needsB ? _b.toMatrix('B', widget.vars) : CMatrix(0, 0);
      final out = f(a, b);
      setState(() {
        _title = title;
        _out = out;
        _error = null;
      });
    } on FormatException catch (e) {
      setState(() {
        _error = e.message;
        _out = null;
      });
    }
  }

  // ------------------------------------------------------- Gauss elimination

  _Out _gauss(CMatrix a, CMatrix b) {
    if (b.cols != 1) {
      throw const FormatException(
          'Gauss steps needs B to be a single column of constants');
    }
    final rows = <List<double>>[];
    for (var i = 0; i < a.rows; i++) {
      final row = <double>[];
      for (var j = 0; j < a.cols; j++) {
        final z = a.at(i, j);
        if (z.im.abs() > 1e-12) {
          throw const FormatException('Steps need real numbers (no i)');
        }
        row.add(z.re);
      }
      final k = b.at(i, 0);
      if (k.im.abs() > 1e-12) {
        throw const FormatException('Steps need real numbers (no i)');
      }
      row.add(k.re);
      rows.add(row);
    }
    final n = a.cols;
    final names = n <= 3
        ? ['x', 'y', 'z'].sublist(0, n)
        : [for (var i = 1; i <= n; i++) 'x$i'];
    return _Out(steps: g.eliminate(rows, names));
  }

  Future<void> _fromEquations() async {
    final ctl = TextEditingController(text: '2x + y = 5\nx - y = 1');
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter equations'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.multiline,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            helperText: 'One per line, or separate with commas',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('Fill A and B'),
          ),
        ],
      ),
    );
    // The controller is left for the garbage collector on purpose: disposing
    // it while the dialog animates out can throw.
    if (text == null || !mounted) return;
    try {
      final sys = g.parseEquations(text);
      final n = sys.rows.length;
      final nv = sys.vars.length;
      if (n > 6 || nv > 6) {
        throw const FormatException(
            'The matrix editor holds at most 6 equations and 6 unknowns');
      }
      _resize(_a, n, nv);
      _resize(_b, n, 1);
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < nv; j++) {
          _a.ctrls[i][j].text = Calculator.format(sys.rows[i][j]);
        }
        _b.ctrls[i][0].text = Calculator.format(sys.rows[i][nv]);
      }
      setState(() {
        _error = null;
        _out = null;
      });
    } on FormatException catch (e) {
      setState(() {
        _error = e.message;
        _out = null;
      });
    }
  }

  // --------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Text('Matrices', style: TextStyle(fontSize: 20)),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _editor('A', _a, scheme),
                    const SizedBox(height: 12),
                    _editor('B', _b, scheme),
                    const SizedBox(height: 12),
                    _ops(),
                    const SizedBox(height: 4),
                    const Text(
                      'Cells accept expressions: 1+2i, sqrt(2), 4.7k, or a '
                      'stored variable like A. Solve means A·X = B, so make '
                      'B a single column for a normal system. "From '
                      'equations" fills A and B from text like 2x + y = 5.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF8A8A94)),
                    ),
                    const SizedBox(height: 12),
                    _result(scheme),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepper(
      String label, int v, int lo, int hi, ValueChanged<int> onChanged) {
    Widget b(IconData i, VoidCallback? f) => IconButton(
          onPressed: f,
          icon: Icon(i, size: 18),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 13, color: Color(0xFF8A8A94))),
        b(Icons.remove, v > lo ? () => onChanged(v - 1) : null),
        Text('$v'),
        b(Icons.add, v < hi ? () => onChanged(v + 1) : null),
      ],
    );
  }

  Widget _editor(String name, _MatInput m, ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Pal.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(name,
                  style: TextStyle(
                      fontSize: 20,
                      color: scheme.primary,
                      fontWeight: FontWeight.bold)),
              const Spacer(),
              _stepper('rows', m.rows, 1, 6, (v) => _resize(m, v, m.cols)),
              const SizedBox(width: 4),
              _stepper('cols', m.cols, 1, 6, (v) => _resize(m, m.rows, v)),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              children: [
                for (final row in m.ctrls)
                  Row(
                    children: [
                      for (final c in row)
                        SizedBox(
                          key: ObjectKey(c),
                          width: 82,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: TextField(
                              controller: c,
                              textAlign: TextAlign.center,
                              autocorrect: false,
                              enableSuggestions: false,
                              style: const TextStyle(fontSize: 15),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: Pal.cell,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 10),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _op(String label, _Out Function(CMatrix, CMatrix) f,
      {bool needsB = false}) {
    return ActionChip(
      label: Text(label),
      onPressed: () => _run(label, f, needsB: needsB),
    );
  }

  Widget _ops() {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        ActionChip(
          avatar: const Icon(Icons.edit_note, size: 18),
          label: const Text('From equations'),
          onPressed: _fromEquations,
        ),
        _op('Gauss steps', _gauss, needsB: true),
        _op('A+B', (a, b) => _Out(matrix: a + b), needsB: true),
        _op('A−B', (a, b) => _Out(matrix: a - b), needsB: true),
        _op('A×B', (a, b) => _Out(matrix: a * b), needsB: true),
        _op('Aᵀ', (a, _) => _Out(matrix: a.transpose())),
        _op('det A', (a, _) => _Out(text: _fmt(a.det()))),
        _op('A⁻¹', (a, _) => _Out(matrix: a.inverse())),
        _op('rank A', (a, _) => _Out(text: '${a.rref().pivots.length}')),
        _op('rref A', (a, _) => _Out(matrix: a.rref().matrix)),
        _op('eig A', (a, _) {
          final ev = a.eigenvalues();
          return _Out(text: [
            for (var i = 0; i < ev.length; i++) 'λ${i + 1} = ${_fmt(ev[i])}',
          ].join('\n'));
        }),
        _op('A·X = B', (a, b) {
          final s = CMatrix.solve(a, b);
          switch (s.kind) {
            case SolveKind.none:
              return const _Out(
                  text: 'No solution: the system is inconsistent.');
            case SolveKind.many:
              return _Out(
                text: 'Infinitely many solutions (rank ${s.rank} of '
                    '${a.cols} unknowns). One particular solution, with the '
                    'free unknowns set to 0:',
                matrix: s.x,
              );
            case SolveKind.unique:
              return _Out(text: 'Unique solution X:', matrix: s.x);
          }
        }, needsB: true),
      ],
    );
  }

  Widget _result(ColorScheme scheme) {
    if (_error != null) {
      return Text(_error!, style: TextStyle(color: scheme.error, fontSize: 16));
    }
    final o = _out;
    if (o == null) return const SizedBox.shrink();
    if (o.steps != null) return _stepsResult(o.steps!, scheme);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_title ?? '',
              style: TextStyle(color: scheme.primary, fontSize: 14)),
          if (o.text != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(o.text!, style: const TextStyle(fontSize: 20)),
            ),
          if (o.matrix != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _grid(o.matrix!),
            ),
        ],
      ),
    );
  }

  Widget _stepsResult(g.ElimResult r, ColorScheme scheme) {
    final good = r.kind != g.SolveKind.none;
    final color = good ? scheme.primary : scheme.error;
    final title = switch (r.kind) {
      g.SolveKind.unique => 'Unique solution',
      g.SolveKind.none => 'No solution',
      g.SolveKind.infinite => 'Infinitely many solutions',
    };
    final grey = scheme.onSurface.withValues(alpha: 0.6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Pal.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Gauss steps: $title',
                  style: TextStyle(fontSize: 15, color: color)),
              const SizedBox(height: 6),
              for (final l in r.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(l, style: const TextStyle(fontSize: 22)),
                ),
              const SizedBox(height: 4),
              Text('Rank ${r.rank} of ${r.vars.length} unknowns',
                  style: TextStyle(fontSize: 13, color: grey)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final s in r.steps) _stepCard(s, r.vars, scheme, grey),
      ],
    );
  }

  Widget _stepCard(
      g.ElimStep s, List<String> vars, ColorScheme scheme, Color grey) {
    final key = s.title == 'Augmented matrix' ||
        s.title == 'Row echelon form' ||
        s.title == 'Reduced row echelon form';
    final nv = vars.length;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Pal.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.title,
            style: TextStyle(
              fontSize: key ? 17 : 15,
              color: key ? scheme.primary : null,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var j = 0; j < nv; j++) _stepCell(vars[j], grey),
                    const SizedBox(width: 14),
                    _stepCell('const', grey),
                  ],
                ),
                for (final row in s.matrix)
                  Row(
                    children: [
                      for (var j = 0; j < row.length; j++) ...[
                        if (j == nv)
                          Container(
                            width: 2,
                            height: 22,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            color: grey,
                          ),
                        _stepCell(g.fmtNum(row[j]), null),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepCell(String s, Color? color) => SizedBox(
        width: 70,
        height: 26,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(s, style: TextStyle(fontSize: 16, color: color)),
        ),
      );

  Widget _grid(CMatrix m) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          border: Border.symmetric(
            vertical: BorderSide(
                color: Pal.text.withValues(alpha: 0.55), width: 2),
          ),
        ),
        child: Column(
          children: [
            for (var i = 0; i < m.rows; i++)
              Row(
                children: [
                  for (var j = 0; j < m.cols; j++)
                    SizedBox(
                      width: 100,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          _fmt(m.at(i, j)),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}