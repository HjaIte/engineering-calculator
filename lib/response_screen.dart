import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'calculator.dart';

class ResponseScreen extends StatefulWidget {
  const ResponseScreen({super.key, this.vars = const {}});

  final Map<String, double> vars;

  @override
  State<ResponseScreen> createState() => _ResponseScreenState();
}

class _ResponseScreenState extends State<ResponseScreen> {
  static const _rows = [
    ['V', '(', ')', '^', 'e', '⌫'],
    ['7', '8', '9', '÷', 'π', 'C'],
    ['4', '5', '6', '×', 'i', 'k'],
    ['1', '2', '3', '-', '√(', 'm'],
    ['0', '.', '+', '∥', 'µ', 'n'],
  ];

  final _ctl = TextEditingController();
  final _focus = FocusNode();
  bool _discrete = false;
  double _d0 = -2, _d1 = 3; // decades of ω for H(s)

  FrequencyResponse? _fr;
  List<ResponsePoint> _pts = [];
  List<ResponsePoint> _cut3 = [];
  List<ResponsePoint> _cut0 = [];
  ResponsePoint? _peak;
  ResponsePoint? _trace;
  String? _error;

  bool get _has => _ctl.text.trim().isNotEmpty;
  String get _v => _discrete ? 'z' : 's';
  double get _w0 => _discrete ? 0 : math.pow(10, _d0).toDouble();
  double get _w1 => _discrete ? math.pi : math.pow(10, _d1).toDouble();

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _update() {
    _trace = null;
    _pts = [];
    _cut3 = [];
    _cut0 = [];
    _peak = null;
    _error = null;
    if (!_has) {
      _fr = null;
      return;
    }
    final fr = FrequencyResponse(_ctl.text,
        discrete: _discrete, vars: widget.vars);
    _fr = fr;
    _error = fr.problem(_w0, _w1, log: !_discrete);
    if (_error != null) return;
    _pts = fr.sample(_w0, _w1, log: !_discrete);
    if (_pts.isEmpty) {
      _error = 'Nothing to plot here';
      return;
    }
    var peak = _pts.first;
    for (final p in _pts) {
      if (p.db > peak.db) peak = p;
    }
    _peak = peak;
    _cut3 = FrequencyResponse.crossings(_pts, peak.db - 3.0103,
        log: !_discrete);
    _cut0 = FrequencyResponse.crossings(_pts, 0, log: !_discrete);
  }

  ResponsePoint? _tracePoint(double w) {
    final h = _fr?.at(w);
    if (h == null || !h.isFinite || h.abs < 1e-12 || _pts.isEmpty) return null;
    final raw = h.arg * 180 / math.pi;
    var best = _pts.first;
    for (final p in _pts) {
      if ((p.w - w).abs() < (best.w - w).abs()) best = p;
    }
    final ph = raw + 360 * ((best.phase - raw) / 360).round();
    return ResponsePoint(w, 20 * math.log(h.abs) / math.ln10, ph);
  }

  void _at(double dx, double width) {
    if (_pts.isEmpty || width <= 0) return;
    final t = (dx / width).clamp(0.0, 1.0).toDouble();
    final w = _discrete
        ? t * math.pi
        : math.pow(10, _d0 + (_d1 - _d0) * t).toDouble();
    setState(() => _trace = _tracePoint(w));
  }

  void _shift(double d) => setState(() {
        _d0 += d;
        _d1 += d;
        _update();
      });

  void _zoom(double d) {
    if (d < 0 && _d1 - _d0 <= 2) return;
    setState(() {
      _d0 -= d;
      _d1 += d;
      _update();
    });
  }

  // ---------------------------------------------------------------- editing

  void _insert(String t) {
    final v = _ctl.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    _ctl.value = TextEditingValue(
      text: v.text.replaceRange(start, end, t),
      selection: TextSelection.collapsed(offset: start + t.length),
    );
  }

  void _backspace() {
    final v = _ctl.value;
    var start = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    if (start == end) {
      if (start == 0) return;
      start -= 1;
    }
    _ctl.value = TextEditingValue(
      text: v.text.replaceRange(start, end, ''),
      selection: TextSelection.collapsed(offset: start),
    );
  }

  void _onKey(String k) {
    setState(() {
      switch (k) {
        case '⌫':
          _backspace();
        case 'C':
          _ctl.clear();
        case 'V':
          _insert(_v);
        default:
          _insert(k);
      }
      _update();
    });
  }

  // --------------------------------------------------------------------- UI

  String _n(num v) => Calculator.format(double.parse(v.toStringAsPrecision(6)));

  String _fw(double w) => _discrete
      ? 'ω = ${_n(w / math.pi)}π rad/sample'
      : 'ω = ${Calculator.formatSI(w)} rad/s '
          '(${Calculator.formatSI(w / (2 * math.pi))}Hz)';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Column(
          children: [
            _header(scheme),
            _field(scheme),
            Expanded(child: _plot(scheme)),
            _info(),
            _keypad(scheme),
          ],
        ),
      ),
    );
  }

  Widget _btn(IconData icon, String tip, VoidCallback onTap) => IconButton(
        tooltip: tip,
        icon: Icon(icon),
        onPressed: onTap,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      );

  Widget _header(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
      child: Row(
        children: [
          _btn(Icons.arrow_back, 'Back', () => Navigator.of(context).pop()),
          const Spacer(),
          if (!_discrete) ...[
            _btn(Icons.chevron_left, 'Lower frequencies', () => _shift(-1)),
            _btn(Icons.chevron_right, 'Higher frequencies', () => _shift(1)),
            _btn(Icons.zoom_out, 'Wider range', () => _zoom(1)),
            _btn(Icons.zoom_in, 'Narrower range', () => _zoom(-1)),
          ],
          const SizedBox(width: 4),
          ActionChip(
            visualDensity: VisualDensity.compact,
            label: Text(_discrete ? 'H(z)' : 'H(s)'),
            onPressed: () => setState(() {
              _discrete = !_discrete;
              _update();
            }),
          ),
        ],
      ),
    );
  }

  Widget _field(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: TextField(
        controller: _ctl,
        focusNode: _focus,
        keyboardType: TextInputType.none,
        showCursor: true,
        autocorrect: false,
        enableSuggestions: false,
        style: const TextStyle(fontSize: 20),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: const Color(0xFF1A1A1F),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          prefixText: _discrete ? 'H(z) = ' : 'H(s) = ',
          prefixStyle: TextStyle(color: scheme.primary, fontSize: 20),
          hintText: _discrete ? '(1+z^-1)÷2' : '1÷(1+s×1k×100n)',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
        onChanged: (_) => setState(_update),
      ),
    );
  }

  Widget _plot(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          return ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _at(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => _at(d.localPosition.dx, width),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BodePainter(
                        pts: _pts,
                        marks: [..._cut3, ..._cut0],
                        discrete: _discrete,
                        x0: _discrete ? 0 : _d0,
                        x1: _discrete ? 1 : _d1,
                        trace: _trace,
                      ),
                    ),
                  ),
                  if (!_has)
                    const Positioned.fill(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Enter a transfer function, for example\n'
                            '1÷(s^2+s+1)  or  (1+z^-1)÷2',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF8A8A94)),
                          ),
                        ),
                      ),
                    ),
                  if (_error != null)
                    Positioned(
                      left: 12,
                      top: 12,
                      right: 12,
                      child: Text(_error!,
                          style: TextStyle(color: scheme.error)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _info() {
    final lines = <String>[];
    if (_has && _error == null && _pts.isNotEmpty) {
      lines.add(_discrete
          ? 'Range 0 … π rad/sample   ·   tap or drag to read values'
          : 'Range ${Calculator.formatSI(_w0)} … ${Calculator.formatSI(_w1)} rad/s'
              '   ·   tap or drag to read values');
    }
    final t = _trace;
    if (t != null) {
      lines.add('${_fw(t.w)}   |H| = ${_n(t.db)} dB '
          '(×${_n(math.pow(10, t.db / 20))})   ∠ ${_n(t.phase)}°');
    }
    final pk = _peak;
    if (pk != null) {
      lines.add('Peak ${_n(pk.db)} dB at ${_fw(pk.w)}');
      for (final c in _cut3.take(4)) {
        lines.add('−3 dB at ${_fw(c.w)}');
      }
      for (final c in _cut0.take(4)) {
        var pm = (180 + c.phase) % 360;
        if (pm > 180) pm -= 360;
        lines.add('0 dB at ${_fw(c.w)}   ∠ ${_n(c.phase)}°   '
            'phase margin ${_n(pm)}°');
      }
    }
    if (lines.isEmpty) return const SizedBox(height: 6);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 110),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(l, style: const TextStyle(fontSize: 14)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _keypad(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Column(
        children: [
          for (final row in _rows)
            Row(
              children: [
                for (final k in row) Expanded(child: _key(k, scheme)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _key(String k, ColorScheme scheme) {
    final isOp = '÷×-+'.contains(k) && k.length == 1;
    final isDigit = '0123456789.'.contains(k) && k.length == 1;
    final Color bg;
    final Color fg;
    if (isOp) {
      bg = scheme.primary;
      fg = scheme.onPrimary;
    } else if (k == '⌫' || k == 'C') {
      bg = const Color(0xFF25252A);
      fg = scheme.primary;
    } else if (isDigit) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.onSurface;
    } else {
      bg = const Color(0xFF1A1A1F);
      fg = const Color(0xFFFFB74D);
    }
    final label = k == 'V' ? _v : (k.length > 1 ? k.replaceAll('(', '') : k);
    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: SizedBox(
        height: 42,
        child: FilledButton(
          onPressed: () => _onKey(k),
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            padding: EdgeInsets.zero,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(label, style: TextStyle(fontSize: isDigit ? 20 : 18)),
        ),
      ),
    );
  }
}

class _BodePainter extends CustomPainter {
  _BodePainter({
    required this.pts,
    required this.marks,
    required this.discrete,
    required this.x0,
    required this.x1,
    required this.trace,
  });

  final List<ResponsePoint> pts, marks;
  final bool discrete;
  final double x0, x1; // log10(ω) range, or ω/π range
  final ResponsePoint? trace;

  double _xv(double w) => discrete ? w / math.pi : math.log(w) / math.ln10;

  static double _step(double range, List<double> choices) {
    for (final c in choices) {
      if (range / c <= 6) return c;
    }
    return choices.last;
  }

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

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF111114));
    if (pts.isEmpty) return;
    const gap = 10.0;
    final ph = (size.height - gap) / 2;
    _panel(canvas, Rect.fromLTWH(0, 0, size.width, ph), (p) => p.db,
        const [1, 2, 5, 10, 20, 40, 60], 0, 'dB');
    _panel(canvas, Rect.fromLTWH(0, ph + gap, size.width, ph), (p) => p.phase,
        const [5, 10, 15, 30, 45, 90, 180, 360], null, '°');
    final t = trace;
    if (t != null) {
      final x = (_xv(t.w) - x0) / (x1 - x0) * size.width;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = const Color(0x99FFFFFF)
          ..strokeWidth = 1,
      );
    }
  }

  void _panel(Canvas canvas, Rect r, double Function(ResponsePoint) val,
      List<double> steps, double? line, String unit) {
    canvas.save();
    canvas.clipRect(r);
    canvas.drawRect(r, Paint()..color = const Color(0xFF16161A));

    var lo = double.infinity, hi = -double.infinity;
    for (final p in pts) {
      lo = math.min(lo, val(p));
      hi = math.max(hi, val(p));
    }
    if (hi - lo < 2) {
      final m = (hi + lo) / 2;
      lo = m - 1;
      hi = m + 1;
    }
    final pad = (hi - lo) * 0.1;
    lo -= pad;
    hi += pad;

    double sx(double w) => r.left + (_xv(w) - x0) / (x1 - x0) * r.width;
    double sy(double v) => r.bottom - (v - lo) / (hi - lo) * r.height;

    final grid = Paint()
      ..color = const Color(0xFF26262C)
      ..strokeWidth = 1;
    final axis = Paint()
      ..color = const Color(0xFF6A6A74)
      ..strokeWidth = 1.5;

    // Vertical grid.
    if (discrete) {
      for (var k = 0; k <= 10; k++) {
        final x = r.left + k / 10 * r.width;
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), grid);
        if (k % 2 == 0) {
          _text(canvas, k == 10 ? 'π' : '${k / 10}π', Offset(x + 3, r.bottom - 14));
        }
      }
    } else {
      for (var k = x0.ceil(); k <= x1.floor(); k++) {
        final x = r.left + (k - x0) / (x1 - x0) * r.width;
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), grid);
        _text(canvas, Calculator.formatSI(math.pow(10, k).toDouble()),
            Offset(x + 3, r.bottom - 14));
      }
    }

    // Horizontal grid.
    final step = _step(hi - lo, steps);
    for (var k = (lo / step).ceil(); k * step <= hi; k++) {
      final v = k * step;
      final y = sy(v);
      canvas.drawLine(Offset(r.left, y), Offset(r.right, y),
          v == line ? axis : grid);
      _text(canvas, Calculator.format(v), Offset(r.left + 3, y - 13));
    }
    _text(canvas, unit, Offset(r.right - 22, r.top + 2));

    // Curve.
    final path = Path();
    var first = true;
    for (final p in pts) {
      final x = sx(p.w), y = sy(val(p));
      if (first) {
        path.moveTo(x, y);
        first = false;
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFF9800)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );

    // -3 dB and 0 dB points, and the trace dot.
    for (final m in marks) {
      final c = Offset(sx(m.w), sy(val(m)));
      canvas.drawCircle(c, 6, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(c, 4, Paint()..color = Colors.white);
    }
    final t = trace;
    if (t != null) {
      final c = Offset(sx(t.w), sy(val(t)));
      canvas.drawCircle(c, 8, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(c, 5.5, Paint()..color = const Color(0xFF69F0AE));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BodePainter old) => true;
}