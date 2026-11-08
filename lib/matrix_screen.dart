import 'package:flutter/material.dart';

import 'calculator.dart';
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
  const _Out({this.text, this.matrix});
  final String? text;
  final CMatrix? matrix;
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
                      'B a single column for a normal system.',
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
        color: const Color(0xFF16161A),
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
                                fillColor: const Color(0xFF1F1F25),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF16161A),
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

  Widget _grid(CMatrix m) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: const BoxDecoration(
          border: Border.symmetric(
            vertical: BorderSide(color: Colors.white54, width: 2),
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