import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'calculator.dart';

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
  static const _insertKeys = [
    'x', '^', '(', ')', 'π', '√(', 'sin(', 'cos(', 'tan(', 'ln(', 'log(', 'e', '!',
  ];

  late final TextEditingController _controller;
  late FunctionPlot _plot;
  late bool _degrees;
  List<PlotPoint> _points = [];
  String? _error;

  double _xMin = -10, _xMax = 10, _yMin = -10, _yMax = 10;

  // Captured at the start of a pan/zoom gesture.
  Size _size = Size.zero;
  double _gx0 = 0, _gx1 = 0, _gy0 = 0, _gy1 = 0;
  Offset _gFocal = Offset.zero;

  bool get _hasFunction => _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _degrees = widget.degrees;
    _controller = TextEditingController(text: widget.initialExpression);
    _replot(resetX: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _replot({bool resetX = false}) {
    _plot = FunctionPlot(_controller.text, degrees: _degrees, vars: widget.vars);
    if (resetX) {
      _xMin = -10;
      _xMax = 10;
      _yMin = -10;
      _yMax = 10;
    }
    if (!_hasFunction) {
      _points = [];
      _error = null;
      return;
    }
    _fitY();
    _refreshPoints();
  }

  void _refreshPoints() {
    if (!_hasFunction) return;
    _error = _plot.problem(_xMin, _xMax);
    _points = _error == null ? _plot.specialPoints(_xMin, _xMax) : [];
  }

  /// Chooses a y range that shows most of the curve, ignoring extreme spikes.
  void _fitY() {
    const n = 300;
    final ys = <double>[];
    for (var i = 0; i <= n; i++) {
      final y = _plot.at(_xMin + (_xMax - _xMin) * i / n);
      if (y.isFinite) ys.add(y);
    }
    if (ys.isEmpty) return; // keep the old view while the input is invalid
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

  void _insert(String t) {
    final v = _controller.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    _controller.value = TextEditingValue(
      text: v.text.replaceRange(start, end, t),
      selection: TextSelection.collapsed(offset: start + t.length),
    );
    _replot();
  }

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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            _input(scheme),
            _insertRow(),
            Expanded(child: _graph(scheme)),
            if (!keyboardOpen) _pointList(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
          const Text('Graph', style: TextStyle(fontSize: 20)),
          const Spacer(),
          ActionChip(
            label: Text(_degrees ? 'DEG' : 'RAD'),
            onPressed: () => setState(() {
              _degrees = !_degrees;
              _replot();
            }),
          ),
          IconButton(
            tooltip: 'Reset view',
            icon: const Icon(Icons.center_focus_strong),
            onPressed: () => setState(() => _replot(resetX: true)),
          ),
        ],
      ),
    );
  }

  Widget _input(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: TextField(
        controller: _controller,
        autofocus: widget.initialExpression.isEmpty,
        autocorrect: false,
        enableSuggestions: false,
        style: const TextStyle(fontSize: 22),
        decoration: InputDecoration(
          filled: true,
          fillColor: const Color(0xFF1A1A1F),
          prefixText: 'f(x) = ',
          prefixStyle: TextStyle(color: scheme.primary, fontSize: 22),
          hintText: 'x^2-4',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
        onChanged: (_) => setState(() => _replot()),
      ),
    );
  }

  Widget _insertRow() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final k in _insertKeys)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                backgroundColor: const Color(0xFF1A1A1F),
                side: BorderSide.none,
                label: Text(
                  k.length > 1 ? k.replaceAll('(', '') : k,
                  style: const TextStyle(
                    color: Color(0xFFFFB74D),
                    fontSize: 16,
                  ),
                ),
                onPressed: () => setState(() => _insert(k)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _graph(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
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
              onDoubleTap: () => setState(() => _replot(resetX: true)),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GraphPainter(
                        plot: _hasFunction ? _plot : null,
                        points: _points,
                        xMin: _xMin,
                        xMax: _xMax,
                        yMin: _yMin,
                        yMax: _yMax,
                        curveColor: scheme.primary,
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

  Widget _pointList() {
    if (!_hasFunction || _error != null) return const SizedBox(height: 8);
    if (_points.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Text('No roots or extrema in view'),
      );
    }
    const maxShown = 40;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 96),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final p in _points.take(maxShown)) _pointChip(p),
            if (_points.length > maxShown)
              Text('+${_points.length - maxShown} more'),
          ],
        ),
      ),
    );
  }

  Widget _pointChip(PlotPoint p) {
    final text = switch (p.kind) {
      PointKind.root => 'Root  x = ${_num(p.x)}',
      PointKind.max => 'Max  (${_num(p.x)}, ${_num(p.y)})',
      PointKind.min => 'Min  (${_num(p.x)}, ${_num(p.y)})',
      PointKind.yIntercept => 'y-int  (0, ${_num(p.y)})',
    };
    return Chip(
      avatar: Icon(Icons.circle, size: 10, color: _kindColor(p.kind)),
      label: Text(text, style: const TextStyle(fontSize: 13)),
      backgroundColor: const Color(0xFF1A1A1F),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

String _num(double v) {
  if (v.abs() < 1e-9) return '0';
  return Calculator.format(double.parse(v.toStringAsPrecision(8)));
}

Color _kindColor(PointKind k) => switch (k) {
      PointKind.root => Colors.white,
      PointKind.max => const Color(0xFFFFD54F),
      PointKind.min => const Color(0xFF4FC3F7),
      PointKind.yIntercept => const Color(0xFF9E9E9E),
    };

/// 1, 2 or 5 times a power of ten, close to [raw].
double _niceStep(double raw) {
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / mag;
  final nice = f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10));
  return nice * mag;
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

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.plot,
    required this.points,
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.curveColor,
  });

  final FunctionPlot? plot;
  final List<PlotPoint> points;
  final double xMin, xMax, yMin, yMax;
  final Color curveColor;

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
      if (k != 0) _text(canvas, Calculator.format(v), Offset(x + 3, labelY));
    }
    for (var k = (yMin / yStep).ceil(); k * yStep <= yMax; k++) {
      final v = k * yStep;
      final y = py(v);
      canvas.drawLine(Offset(0, y), Offset(w, y), k == 0 ? axis : grid);
      if (k != 0) _text(canvas, Calculator.format(v), Offset(labelX, y - 15));
    }

    final f = plot;
    if (f != null) {
      final path = Path();
      var pen = false;
      double? prevY;
      final n = (w / 2).ceil();
      for (var i = 0; i <= n; i++) {
        final x = xMin + (xMax - xMin) * i / n;
        final y = f.at(x);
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
          ..color = curveColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );
    }

    for (final p in points) {
      if (p.x < xMin || p.x > xMax || p.y < yMin || p.y > yMax) continue;
      final c = Offset(px(p.x), py(p.y));
      canvas.drawCircle(c, 7, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(c, 5, Paint()..color = _kindColor(p.kind));
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) => true;
}