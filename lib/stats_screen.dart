import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'calculator.dart';
import 'stats.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, this.vars = const {}});

  final Map<String, double> vars;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final _x = TextEditingController(text: '2, 4, 4, 4, 5, 5, 7, 9');
  final _y = TextEditingController();

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  String _n(double v) => v.isNaN
      ? '—'
      : Calculator.format(double.parse(v.toStringAsPrecision(10)));

  Widget _field(TextEditingController c, String label, String hint) {
    return TextField(
      controller: c,
      minLines: 2,
      maxLines: 4,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.multiline,
      style: const TextStyle(fontSize: 17),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: const Color(0xFF1A1A1F),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _tile(String label, String value) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF16161A),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF8A8A94))),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 18)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String? error;
    Stats? st;
    LinearFit? fit;
    var xs = <double>[];
    var ys = <double>[];
    try {
      xs = parseNumberList(_x.text, vars: widget.vars);
      ys = parseNumberList(_y.text, vars: widget.vars);
      if (xs.isNotEmpty) st = Stats.of(xs);
      if (ys.isNotEmpty) fit = linearFit(xs, ys);
    } on FormatException catch (e) {
      error = e.message;
    }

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
                  const Text('Statistics', style: TextStyle(fontSize: 20)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                children: [
                  _field(_x, 'Data (X)', '1, 2, 3   or   4.7k 10k 2.2k'),
                  const SizedBox(height: 10),
                  _field(_y, 'Y values (optional, for a line fit)',
                      'same number of values as X'),
                  const SizedBox(height: 12),
                  if (error != null)
                    Text(error,
                        style: TextStyle(color: scheme.error, fontSize: 16)),
                  if (st != null)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _tile('Count n', '${st.n}'),
                        _tile('Sum', _n(st.sum)),
                        _tile('Mean', _n(st.mean)),
                        _tile('Median', _n(st.median)),
                        _tile(
                            'Mode',
                            st.modes.isEmpty
                                ? 'none'
                                : st.modes.take(4).map(_n).join(', ')),
                        _tile('Min', _n(st.min)),
                        _tile('Max', _n(st.max)),
                        _tile('Range', _n(st.range)),
                        _tile('Q1', _n(st.q1)),
                        _tile('Q3', _n(st.q3)),
                        _tile('IQR', _n(st.iqr)),
                        _tile('Sample σ (s)', _n(st.stdev)),
                        _tile('Population σ', _n(st.popStdev)),
                        _tile('Sample variance', _n(st.variance)),
                        _tile('Population variance', _n(st.popVariance)),
                      ],
                    ),
                  if (fit != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      'y = ${_n(fit.slope)}·x ${fit.intercept < 0 ? '-' : '+'} ${_n(fit.intercept.abs())}',
                      style: TextStyle(fontSize: 20, color: scheme.primary),
                    ),
                    const SizedBox(height: 4),
                    Text('r = ${_n(fit.r)}     R² = ${_n(fit.r2)}',
                        style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 240,
                      width: double.infinity,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CustomPaint(
                          painter: _ScatterPainter(xs, ys, fit),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScatterPainter extends CustomPainter {
  _ScatterPainter(this.xs, this.ys, this.fit);

  final List<double> xs, ys;
  final LinearFit fit;

  void _text(Canvas canvas, String s, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: const TextStyle(color: Color(0xFF8A8A94), fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  String _l(double v) =>
      Calculator.format(double.parse(v.toStringAsPrecision(4)));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF111114));
    if (xs.isEmpty || xs.length != ys.length) return;
    var x0 = xs.reduce(math.min), x1 = xs.reduce(math.max);
    var y0 = ys.reduce(math.min), y1 = ys.reduce(math.max);
    if (x1 - x0 < 1e-12) {
      x0 -= 1;
      x1 += 1;
    }
    if (y1 - y0 < 1e-12) {
      y0 -= 1;
      y1 += 1;
    }
    final px = (x1 - x0) * 0.1, py = (y1 - y0) * 0.1;
    x0 -= px;
    x1 += px;
    y0 -= py;
    y1 += py;
    double sx(double x) => (x - x0) / (x1 - x0) * size.width;
    double sy(double y) => size.height - (y - y0) / (y1 - y0) * size.height;

    final axis = Paint()
      ..color = const Color(0xFF6A6A74)
      ..strokeWidth = 1.2;
    if (x0 < 0 && x1 > 0) {
      canvas.drawLine(Offset(sx(0), 0), Offset(sx(0), size.height), axis);
    }
    if (y0 < 0 && y1 > 0) {
      canvas.drawLine(Offset(0, sy(0)), Offset(size.width, sy(0)), axis);
    }

    canvas.drawLine(
      Offset(sx(x0), sy(fit.slope * x0 + fit.intercept)),
      Offset(sx(x1), sy(fit.slope * x1 + fit.intercept)),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2,
    );
    for (var i = 0; i < xs.length; i++) {
      canvas.drawCircle(Offset(sx(xs[i]), sy(ys[i])), 5,
          Paint()..color = const Color(0xFFFF9800));
    }
    _text(canvas, _l(x0), Offset(4, size.height - 14));
    _text(canvas, _l(x1), Offset(size.width - 40, size.height - 14));
    _text(canvas, _l(y1), const Offset(4, 4));
    _text(canvas, _l(y0), Offset(4, size.height - 28));
  }

  @override
  bool shouldRepaint(covariant _ScatterPainter old) => true;
}