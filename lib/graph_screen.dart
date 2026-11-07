import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'calculator.dart';

const _curveColors = [
  Color(0xFFFF9800), // orange
  Color(0xFF448AFF), // blue
  Color(0xFF69F0AE), // green
  Color(0xFFE040FB), // purple
];

/// One function row: its text, cursor and last analysis.
class _Fn {
  _Fn(String text)
      : controller = TextEditingController(text: text),
        focus = FocusNode();

  final TextEditingController controller;
  final FocusNode focus;
  FunctionPlot plot = FunctionPlot('');
  String? error;

  bool get active => controller.text.trim().isNotEmpty;
  bool get ok => active && error == null;

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

class _Trace {
  const _Trace(this.curve, this.x, this.y);
  final int curve;
  final double x, y;
}

class _Integral {
  const _Integral(this.curve, this.a, this.b, this.value);
  final int curve;
  final double a, b, value;
}

class _Curve {
  const _Curve(this.plot, this.color);
  final FunctionPlot plot;
  final Color color;
}

class _Shade {
  const _Shade(this.plot, this.color, this.a, this.b);
  final FunctionPlot plot;
  final Color color;
  final double a, b;
}

class GraphScreen extends StatefulWidget {
  const GraphScreen({
    super.key,
    this.initialExpression = '',
    this.degrees = false,
    this.vars = const {},
  });

  final String initialExpression;
  final bool degrees;
  final Map<String, double> vars;

  @override
  State<GraphScreen> createState() => _GraphScreenState();
}

class _GraphScreenState extends State<GraphScreen> {
  // 6 columns. '0' and 'x²' are double width, so the last row also adds to 6.
  static const _padRows = [
    ['asin(', 'acos(', 'atan(', '√(', 'π', '⌫'],
    ['sin(', 'cos(', 'tan(', 'ln(', 'e', 'C'],
    ['x', '7', '8', '9', '÷', 'log('],
    ['^', '4', '5', '6', '×', '!'],
    ['(', '1', '2', '3', '-', '+'],
    [')', '0', '.', 'x²'],
  ];

  final List<_Fn> _fns = [];
  int _active = 0;
  late bool _degrees;
  bool _showPad = true;

  List<PlotPoint> _points = [];
  _Trace? _trace;
  _Integral? _integral;

  double _xMin = -10, _xMax = 10, _yMin = -10, _yMax = 10;

  // Captured at the start of a pan/zoom gesture.
  Size _size = Size.zero;
  double _gx0 = 0, _gx1 = 0, _gy0 = 0, _gy1 = 0;
  Offset _gFocal = Offset.zero;

  bool get _multi => _fns.where((f) => f.ok).length > 1;

  @override
  void initState() {
    super.initState();
    _degrees = widget.degrees;
    _fns.add(_attach(_Fn(widget.initialExpression)));
    _replot(resetView: true);
  }

  @override
  void dispose() {
    for (final f in _fns) {
      f.dispose();
    }
    super.dispose();
  }

  /// Remembers which row is being edited when it gets focus.
  _Fn _attach(_Fn f) {
    f.focus.addListener(() {
      if (!mounted || !f.focus.hasFocus) return;
      final i = _fns.indexOf(f);
      if (i >= 0 && i != _active) setState(() => _active = i);
    });
    return f;
  }

  // ---------------------------------------------------------------- analysis

  void _replot({bool resetView = false}) {
    for (var i = 0; i < _fns.length; i++) {
      _fns[i].plot = FunctionPlot(
        _fns[i].controller.text,
        degrees: _degrees,
        vars: widget.vars,
        index: i,
      );
    }
    _trace = null;
    _integral = null;
    if (resetView) {
      _xMin = -10;
      _xMax = 10;
      _yMin = -10;
      _yMax = 10;
    }
    if (_fns.any((f) => f.active)) _fitY();
    _refreshPoints();
  }

  void _refreshPoints() {
    _points = [];
    for (final f in _fns) {
      f.error = f.active ? f.plot.problem(_xMin, _xMax) : null;
      if (f.ok) _points.addAll(f.plot.specialPoints(_xMin, _xMax));
    }
    for (var i = 0; i < _fns.length; i++) {
      for (var j = i + 1; j < _fns.length; j++) {
        if (_fns[i].ok && _fns[j].ok) {
          _points.addAll(
              _fns[i].plot.intersections(_fns[j].plot, _xMin, _xMax));
        }
      }
    }
  }

  /// Chooses a y range that shows most of every curve, ignoring spikes.
  void _fitY() {
    const n = 300;
    final ys = <double>[];
    for (final f in _fns) {
      if (!f.active) continue;
      for (var i = 0; i <= n; i++) {
        final y = f.plot.at(_xMin + (_xMax - _xMin) * i / n);
        if (y.isFinite) ys.add(y);
      }
    }
    if (ys.isEmpty) return; // keep the old view while input is invalid
    ys.sort();
    var lo = ys[(ys.length * 0.02).floor()];
    var hi = ys[math.min(ys.length - 1, (ys.length * 0.98).floor())];
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.15;
    _yMin = lo - pad;
    _yMax = hi + pad;
  }

  // ------------------------------------------------------------- editing

  void _addFunction() {
    if (_fns.length >= _curveColors.length) return;
    _fns.add(_attach(_Fn('')));
    _active = _fns.length - 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fns[_active].focus.requestFocus();
    });
  }

  void _removeFunction(int i) {
    if (_fns.length <= 1) return;
    final f = _fns.removeAt(i);
    if (_active >= _fns.length) {
      _active = _fns.length - 1;
    } else if (_active > i) {
      _active -= 1;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => f.dispose());
    _replot();
  }

  void _insert(String t) {
    final c = _fns[_active].controller;
    final v = c.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    c.value = TextEditingValue(
      text: v.text.replaceRange(start, end, t),
      selection: TextSelection.collapsed(offset: start + t.length),
    );
  }

  void _backspace() {
    final c = _fns[_active].controller;
    final v = c.value;
    var start = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    if (start == end) {
      if (start == 0) return;
      start -= 1;
    }
    c.value = TextEditingValue(
      text: v.text.replaceRange(start, end, ''),
      selection: TextSelection.collapsed(offset: start),
    );
  }

  void _onPad(String k) {
    setState(() {
      switch (k) {
        case '⌫':
          _backspace();
        case 'C':
          _fns[_active].controller.clear();
        case 'x²':
          _insert('^2');
        default:
          _insert(k);
      }
      _replot();
    });
  }

  // ------------------------------------------------------------- gestures

  void _onScaleStart(ScaleStartDetails d) {
    _gx0 = _xMin;
    _gx1 = _xMax;
    _gy0 = _yMin;
    _gy1 = _yMax;
    _gFocal = d.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (_size.width <= 0 || _size.height <= 0) return;
    final scale = d.scale.clamp(0.01, 100.0).toDouble();
    final w0 = _gx1 - _gx0;
    final h0 = _gy1 - _gy0;
    // The data point under the finger at the start stays under the finger.
    final fx = _gx0 + _gFocal.dx / _size.width * w0;
    final fy = _gy1 - _gFocal.dy / _size.height * h0;
    final w = w0 / scale;
    final h = h0 / scale;
    if (w < 1e-9 || w > 1e9 || h < 1e-9 || h > 1e9) return;
    setState(() {
      _xMin = fx - d.localFocalPoint.dx / _size.width * w;
      _xMax = _xMin + w;
      _yMax = fy + d.localFocalPoint.dy / _size.height * h;
      _yMin = _yMax - h;
    });
  }

  /// Tap: snap to a marked point if one is close, else trace the nearest curve.
  void _onTap(Offset p) {
    if (_size.width <= 0 || _size.height <= 0) return;
    double px(double x) => (x - _xMin) / (_xMax - _xMin) * _size.width;
    double py(double y) => (_yMax - y) / (_yMax - _yMin) * _size.height;

    PlotPoint? best;
    var bestDist = 22.0;
    for (final pt in _points) {
      final dist = (Offset(px(pt.x), py(pt.y)) - p).distance;
      if (dist < bestDist) {
        bestDist = dist;
        best = pt;
      }
    }
    if (best != null) {
      setState(() => _trace = _Trace(best!.curve, best.x, best.y));
      return;
    }

    final x = _xMin + p.dx / _size.width * (_xMax - _xMin);
    int? bestCurve;
    var bestY = 0.0;
    var bestGap = 40.0;
    for (var i = 0; i < _fns.length; i++) {
      if (!_fns[i].ok) continue;
      final y = _fns[i].plot.at(x);
      if (!y.isFinite) continue;
      final gap = (py(y) - p.dy).abs();
      if (gap < bestGap) {
        bestGap = gap;
        bestCurve = i;
        bestY = y;
      }
    }
    setState(
        () => _trace = bestCurve == null ? null : _Trace(bestCurve, x, bestY));
  }

  // ------------------------------------------------------------- integral

  Future<void> _integralDialog() async {
    final choices = [
      for (var i = 0; i < _fns.length; i++)
        if (_fns[i].ok) i,
    ];
    if (choices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid function first')),
      );
      return;
    }
    var sel = choices.contains(_active) ? _active : choices.first;
    final fromCtl = TextEditingController(text: '0');
    final toCtl = TextEditingController(text: '1');
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A1F),
          title: const Text('Definite integral'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (choices.length > 1)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final i in choices)
                      ChoiceChip(
                        label: Text('f${i + 1}'),
                        selected: sel == i,
                        onSelected: (_) => setDialog(() => sel = i),
                      ),
                  ],
                ),
              TextField(
                controller: fromCtl,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'From x ='),
              ),
              TextField(
                controller: toCtl,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'To x ='),
              ),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(err!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  final a =
                      Calculator.evaluate(fromCtl.text, vars: widget.vars);
                  final b = Calculator.evaluate(toCtl.text, vars: widget.vars);
                  final value = _fns[sel].plot.integrate(a, b);
                  Navigator.pop(ctx);
                  _setIntegral(sel, a, b, value);
                } on FormatException catch (e) {
                  setDialog(() => err = e.message);
                }
              },
              child: const Text('Calculate'),
            ),
          ],
        ),
      ),
    );
    // The text controllers are left for the garbage collector on purpose:
    // disposing them while the dialog animates out can throw.
  }

  void _setIntegral(int curve, double a, double b, double value) {
    setState(() {
      final lo = math.min(a, b), hi = math.max(a, b);
      if (lo < _xMin || hi > _xMax) {
        final pad = (hi - lo) * 0.1;
        _xMin = math.min(_xMin, lo - pad);
        _xMax = math.max(_xMax, hi + pad);
        _fitY();
        _refreshPoints();
      }
      _trace = null;
      _integral = _Integral(curve, a, b, value);
    });
  }

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Column(
          children: [
            _header(scheme),
            _functionRows(),
            Expanded(child: _graph(scheme)),
            _info(),
            if (_showPad) _keypad(scheme),
          ],
        ),
      ),
    );
  }

  Widget _header(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Add function',
            visualDensity: VisualDensity.compact,
            color: scheme.primary,
            icon: const Icon(Icons.add),
            onPressed: _fns.length < _curveColors.length
                ? () => setState(_addFunction)
                : null,
          ),
          IconButton(
            tooltip: 'Integral',
            visualDensity: VisualDensity.compact,
            color: scheme.primary,
            icon: const Text('∫', style: TextStyle(fontSize: 24)),
            onPressed: _integralDialog,
          ),
          IconButton(
            tooltip: _showPad ? 'Hide keypad' : 'Show keypad',
            visualDensity: VisualDensity.compact,
            icon: Icon(_showPad ? Icons.keyboard_hide : Icons.keyboard),
            onPressed: () => setState(() => _showPad = !_showPad),
          ),
          IconButton(
            tooltip: 'Reset view',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.center_focus_strong),
            onPressed: () => setState(() => _replot(resetView: true)),
          ),
          const SizedBox(width: 4),
          ActionChip(
            label: Text(_degrees ? 'DEG' : 'RAD'),
            onPressed: () => setState(() {
              _degrees = !_degrees;
              _replot();
            }),
          ),
        ],
      ),
    );
  }

  Widget _functionRows() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
      child: Column(
        children: [
          for (var i = 0; i < _fns.length; i++) _functionRow(i),
        ],
      ),
    );
  }

  Widget _functionRow(int i) {
    final f = _fns[i];
    final color = _curveColors[i];
    return Padding(
      key: ObjectKey(f),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: f.controller,
              focusNode: f.focus,
              autofocus: i == 0 && widget.initialExpression.isEmpty,
              keyboardType: TextInputType.none, // use the keypad below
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
                prefixText: 'f${i + 1}(x) = ',
                prefixStyle: TextStyle(color: color, fontSize: 20),
                hintText: i == 0 ? 'x^2-4' : '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (_) => setState(_replot),
            ),
          ),
          if (_fns.length > 1)
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => setState(() => _removeFunction(i)),
            ),
        ],
      ),
    );
  }

  Widget _graph(ColorScheme scheme) {
    final curves = [
      for (var i = 0; i < _fns.length; i++)
        if (_fns[i].ok) _Curve(_fns[i].plot, _curveColors[i]),
    ];
    final g = _integral;
    _Shade? shade;
    if (g != null && g.curve < _fns.length && _fns[g.curve].ok) {
      shade = _Shade(_fns[g.curve].plot, _curveColors[g.curve], g.a, g.b);
    }
    final errors = [
      for (var i = 0; i < _fns.length; i++)
        if (_fns[i].active && _fns[i].error != null)
          _fns.length > 1 ? 'f${i + 1}: ${_fns[i].error}' : _fns[i].error!,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: LayoutBuilder(
        builder: (context, box) {
          _size = Size(box.maxWidth, box.maxHeight);
          return ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onScaleEnd: (_) => setState(_refreshPoints),
              onTapUp: (d) => _onTap(d.localPosition),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GraphPainter(
                        curves: curves,
                        points: _points,
                        xMin: _xMin,
                        xMax: _xMax,
                        yMin: _yMin,
                        yMax: _yMax,
                        shade: shade,
                        trace: _trace,
                      ),
                    ),
                  ),
                  if (errors.isNotEmpty)
                    Positioned(
                      left: 12,
                      top: 12,
                      right: 12,
                      child: Text(errors.join('\n'),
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

  Widget _infoLine(Color c, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Icon(Icons.circle, size: 10, color: c),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
          ],
        ),
      );

  Widget _info() {
    final lines = <Widget>[];
    final t = _trace;
    if (t != null && t.curve < _fns.length) {
      final label = _multi ? 'f${t.curve + 1}    ' : '';
      lines.add(_infoLine(_curveColors[t.curve],
          '${label}x = ${_num(t.x)}    y = ${_num(t.y)}'));
    }
    final g = _integral;
    if (g != null && g.curve < _fns.length) {
      lines.add(Row(
        children: [
          Expanded(
            child: _infoLine(
              _curveColors[g.curve],
              '∫ f${g.curve + 1} dx   ${_num(g.a)} → ${_num(g.b)}   =   ${_num(g.value)}',
            ),
          ),
          IconButton(
            tooltip: 'Clear integral',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _integral = null),
          ),
        ],
      ));
    }
    const maxShown = 40;
    final shown = _points.take(maxShown).toList();
    if (lines.isEmpty && shown.isEmpty) return const SizedBox(height: 6);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 104),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...lines,
            if (shown.isNotEmpty)
              Wrap(
                spacing: 6,
                children: [for (final p in shown) _pointChip(p)],
              ),
            if (_points.length > maxShown)
              Text('+${_points.length - maxShown} more'),
          ],
        ),
      ),
    );
  }

  Widget _pointChip(PlotPoint p) {
    final f = _multi ? 'f${p.curve + 1} ' : '';
    final text = switch (p.kind) {
      PointKind.root => '${f}root  x = ${_num(p.x)}',
      PointKind.max => '${f}max  (${_num(p.x)}, ${_num(p.y)})',
      PointKind.min => '${f}min  (${_num(p.x)}, ${_num(p.y)})',
      PointKind.yIntercept => '${f}y-int  (0, ${_num(p.y)})',
      PointKind.intersection =>
        'f${p.curve + 1} ∩ f${(p.other ?? 0) + 1}  (${_num(p.x)}, ${_num(p.y)})',
    };
    return ActionChip(
      avatar: Icon(Icons.circle, size: 10, color: _kindColor(p.kind)),
      label: Text(text, style: const TextStyle(fontSize: 13)),
      backgroundColor: const Color(0xFF1A1A1F),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onPressed: () => setState(() => _trace = _Trace(p.curve, p.x, p.y)),
    );
  }

  Widget _keypad(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in _padRows)
            Row(
              children: [
                for (final k in row)
                  Expanded(
                    flex: (k == '0' || k == 'x²') ? 2 : 1,
                    child: _padKey(k, scheme),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _padKey(String k, ColorScheme scheme) {
    final isOp = k.length == 1 && '÷×-+'.contains(k);
    final isDigit = k.length == 1 && '0123456789.'.contains(k);
    final isArc = k == 'asin(' || k == 'acos(' || k == 'atan(';

    Color bg;
    Color fg;
    BorderSide side = BorderSide.none;
    if (isOp) {
      bg = scheme.primary;
      fg = scheme.onPrimary;
    } else if (k == '⌫' || k == 'C') {
      bg = const Color(0xFF25252A);
      fg = scheme.primary;
    } else if (isDigit) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.onSurface;
    } else if (isArc) {
      bg = const Color(0xFF2B1A08);
      fg = const Color(0xFFFFB74D);
      side = const BorderSide(color: Color(0xFF8A5200), width: 1);
    } else {
      bg = const Color(0xFF1A1A1F);
      fg = const Color(0xFFFFB74D);
    }

    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: SizedBox(
        height: 38,
        child: FilledButton(
          onPressed: () => _onPad(k),
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            padding: EdgeInsets.zero,
            side: side,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            _padLabel(k),
            style: TextStyle(fontSize: (isDigit || isOp) ? 20 : 16),
          ),
        ),
      ),
    );
  }
}

String _padLabel(String k) => switch (k) {
      'asin(' => 'sin⁻¹',
      'acos(' => 'cos⁻¹',
      'atan(' => 'tan⁻¹',
      _ => k.length > 1 ? k.replaceAll('(', '') : k,
    };

String _num(double v) {
  if (v.abs() < 1e-9) return '0';
  return Calculator.format(double.parse(v.toStringAsPrecision(8)));
}

Color _kindColor(PointKind k) => switch (k) {
      PointKind.root => Colors.white,
      PointKind.max => const Color(0xFFFFD54F),
      PointKind.min => const Color(0xFF4DD0E1),
      PointKind.yIntercept => const Color(0xFF9E9E9E),
      PointKind.intersection => const Color(0xFFFF5252),
    };

/// 1, 2 or 5 times a power of ten, close to [raw].
double _niceStep(double raw) {
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / mag;
  final nice = f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10));
  return nice * mag;
}

void _label(Canvas canvas, String s, Offset at) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: const TextStyle(color: Color(0xFF8A8A94), fontSize: 11),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, at);
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.curves,
    required this.points,
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    this.shade,
    this.trace,
  });

  final List<_Curve> curves;
  final List<PlotPoint> points;
  final double xMin, xMax, yMin, yMax;
  final _Shade? shade;
  final _Trace? trace;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0) return;
    double px(double x) => (x - xMin) / (xMax - xMin) * w;
    double py(double y) => (yMax - y) / (yMax - yMin) * h;

    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF111114));

    final grid = Paint()
      ..color = const Color(0xFF1E1E24)
      ..strokeWidth = 1;
    final axis = Paint()
      ..color = const Color(0xFF6A6A74)
      ..strokeWidth = 1.5;

    final xStep = _niceStep((xMax - xMin) / 6);
    final yStep = _niceStep((yMax - yMin) / 8);
    // Labels follow the axes but stay on screen.
    final labelY = math.min(math.max(py(0) + 3, 2.0), h - 16);
    final labelX = math.min(math.max(px(0) + 4, 2.0), w - 48);

    for (var k = (xMin / xStep).ceil(); k * xStep <= xMax; k++) {
      final v = k * xStep;
      final x = px(v);
      canvas.drawLine(Offset(x, 0), Offset(x, h), k == 0 ? axis : grid);
      if (k != 0) _label(canvas, Calculator.format(v), Offset(x + 3, labelY));
    }
    for (var k = (yMin / yStep).ceil(); k * yStep <= yMax; k++) {
      final v = k * yStep;
      final y = py(v);
      canvas.drawLine(Offset(0, y), Offset(w, y), k == 0 ? axis : grid);
      if (k != 0) _label(canvas, Calculator.format(v), Offset(labelX, y - 15));
    }

    // Integral area.
    final s = shade;
    if (s != null) {
      final a = math.max(math.min(s.a, s.b), xMin);
      final b = math.min(math.max(s.a, s.b), xMax);
      if (b > a) {
        final area = Path()..moveTo(px(a), py(0));
        const n = 240;
        for (var i = 0; i <= n; i++) {
          final x = a + (b - a) * i / n;
          var y = s.plot.at(x);
          if (!y.isFinite) y = 0;
          area.lineTo(px(x), py(y).clamp(-1e5, 1e5).toDouble());
        }
        area.lineTo(px(b), py(0));
        area.close();
        canvas.drawPath(
            area, Paint()..color = s.color.withValues(alpha: 0.25));
      }
    }

    // Curves.
    for (final c in curves) {
      final path = Path();
      var pen = false;
      double? prevY;
      final n = (w / 2).ceil();
      for (var i = 0; i <= n; i++) {
        final x = xMin + (xMax - xMin) * i / n;
        final y = c.plot.at(x);
        if (!y.isFinite) {
          pen = false;
          prevY = null;
          continue;
        }
        // Lift the pen across vertical asymptotes such as tan(x).
        if (pen &&
            prevY != null &&
            prevY.sign != y.sign &&
            (y - prevY).abs() > (yMax - yMin) * 1.5) {
          pen = false;
        }
        final sx = px(x);
        final sy = py(y).clamp(-1e5, 1e5).toDouble();
        if (pen) {
          path.lineTo(sx, sy);
        } else {
          path.moveTo(sx, sy);
        }
        pen = true;
        prevY = y;
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = c.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Roots, extrema, intersections.
    for (final p in points) {
      if (p.x < xMin || p.x > xMax || p.y < yMin || p.y > yMax) continue;
      final c = Offset(px(p.x), py(p.y));
      canvas.drawCircle(c, 7, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(c, 5, Paint()..color = _kindColor(p.kind));
    }

    // Trace marker.
    final t = trace;
    if (t != null) {
      final color = _curveColors[t.curve];
      final c = Offset(px(t.x), py(t.y));
      final line = Paint()
        ..color = color.withValues(alpha: 0.5)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, h), line);
      canvas.drawLine(Offset(0, c.dy), Offset(w, c.dy), line);
      canvas.drawCircle(c, 9, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(c, 7, Paint()..color = Colors.white);
      canvas.drawCircle(c, 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) => true;
}