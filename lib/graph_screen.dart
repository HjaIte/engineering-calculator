import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'calculator.dart';
import 'haptics.dart';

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
  const _Trace(this.curve, this.x, this.y, [this.slope]);
  final int curve;
  final double x, y;
  final double? slope;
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

/// A rendered domain-colouring image and the window it covers.
class _ZImage {
  const _ZImage(this.image, this.xMin, this.xMax, this.yMin, this.yMax);
  final ui.Image image;
  final double xMin, xMax, yMin, yMax;
}

Future<ui.Image> _decode(Uint8List px, int w, int h) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}

class GraphScreen extends StatefulWidget {
  const GraphScreen({
    super.key,
    this.initialExpression = '',
    this.degrees = false,
    this.vars = const {},
    this.startInPlane = false,
  });

  final String initialExpression;
  final bool degrees;
  final Map<String, double> vars;

  /// Open in the z-plane (complex) view.
  final bool startInPlane;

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

  static const _planePadRows = [
    ['abs(', 'arg(', 'conj(', 'π', 'e', '⌫'],
    ['sin(', 'cos(', 'tan(', 'exp(', 'ln(', 'C'],
    ['z', '7', '8', '9', '÷', 'i'],
    ['^', '4', '5', '6', '×', '√('],
    ['(', '1', '2', '3', '-', '+'],
    [')', '0', '.', 'z²'],
  ];

  final List<_Fn> _fns = [];
  late final _Fn _zFn;
  int _active = 0;
  late bool _degrees;
  bool _showPad = true;
  bool _plane = false;
  bool _unitCircle = true;

  List<PlotPoint> _points = [];
  _Trace? _trace;
  _Integral? _integral;

  // z-plane state
  ComplexPlot _zPlot = ComplexPlot('');
  _ZImage? _zImg;
  List<Complex> _zZeros = [];
  List<Complex> _zPoles = [];
  String? _zError;
  Complex? _zTrace;
  int _zGen = 0;
  Timer? _zTimer;
  Size _zSize = Size.zero;

  double _xMin = -10, _xMax = 10, _yMin = -10, _yMax = 10;

  /// The view of the mode that is not showing (swapped on mode change).
  List<double> _otherView = [-3, 3, -3, 3];

  // Captured at the start of a pan/zoom gesture.
  Size _size = Size.zero;
  double _gx0 = 0, _gx1 = 0, _gy0 = 0, _gy1 = 0;
  Offset _gFocal = Offset.zero;

  _Fn get _cur => _plane ? _zFn : _fns[_active];

  bool get _multi => _fns.where((f) => f.ok).length > 1;

  @override
  void initState() {
    super.initState();
    _degrees = widget.degrees;
    _zFn = _Fn('');
    _fns.add(_attach(_Fn(widget.initialExpression)));
    _replot(resetView: true);
    if (widget.startInPlane) _switchMode();
  }

  @override
  void dispose() {
    _zTimer?.cancel();
    for (final f in _fns) {
      f.dispose();
    }
    _zFn.dispose();
    _zImg?.image.dispose();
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

  void _rebuildReal() {
    for (var i = 0; i < _fns.length; i++) {
      _fns[i].plot = FunctionPlot(
        _fns[i].controller.text,
        degrees: _degrees,
        vars: widget.vars,
        index: i,
      );
    }
  }

  void _replot({bool resetView = false}) {
    if (_plane) {
      _replotPlane(resetView);
      return;
    }
    _rebuildReal();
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

  // ------------------------------------------------------------- z-plane

  void _switchMode() {
    final saved = [_xMin, _xMax, _yMin, _yMax];
    _xMin = _otherView[0];
    _xMax = _otherView[1];
    _yMin = _otherView[2];
    _yMax = _otherView[3];
    _otherView = saved;
    _plane = !_plane;
    _trace = null;
    _zTrace = null;
    if (_plane) {
      _equalize();
      _replot();
    } else {
      _zTimer?.cancel();
      _rebuildReal();
      _refreshPoints();
    }
  }

  /// The complex plane needs the same scale on both axes.
  void _equalize() {
    if (_size.width <= 0 || _size.height <= 0) return;
    final cy = (_yMin + _yMax) / 2;
    final half = (_xMax - _xMin) * _size.height / _size.width / 2;
    _yMin = cy - half;
    _yMax = cy + half;
  }

  void _replotPlane(bool resetView) {
    _zPlot = ComplexPlot(_zFn.controller.text,
        degrees: _degrees, vars: widget.vars);
    _zTrace = null;
    if (resetView) {
      _xMin = -3;
      _xMax = 3;
      _yMin = -3;
      _yMax = 3;
      _equalize();
    }
    _scheduleZ();
  }

  void _scheduleZ([int ms = 250]) {
    _zTimer?.cancel();
    _zTimer = Timer(Duration(milliseconds: ms), _refreshZ);
  }

  void _setZImage(_ZImage? next) {
    final old = _zImg;
    _zImg = next;
    if (old != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => old.image.dispose());
    }
  }

  Future<void> _refreshZ() async {
    if (!mounted || !_plane || _size.width <= 0 || _size.height <= 0) return;
    if (!_zFn.active) {
      _zGen++;
      setState(() {
        _setZImage(null);
        _zZeros = [];
        _zPoles = [];
        _zError = null;
      });
      return;
    }
    final gen = ++_zGen;
    const w = 110;
    final h = (w * _size.height / _size.width).round().clamp(20, 260).toInt();
    final job = DomainJob(
      expression: _zFn.controller.text,
      degrees: _degrees,
      vars: widget.vars,
      xMin: _xMin,
      xMax: _xMax,
      yMin: _yMin,
      yMax: _yMax,
      width: w,
      height: h,
    );
    final res = await compute(renderDomainColoring, job);
    if (!mounted || gen != _zGen) return;
    ui.Image? img;
    if (res.error == null) img = await _decode(res.pixels, w, h);
    if (!mounted || gen != _zGen) {
      img?.dispose();
      return;
    }
    setState(() {
      _zError = res.error;
      _zZeros = res.zeros;
      _zPoles = res.poles;
      // On an error keep the previous picture while you are still typing.
      if (img != null) {
        _setZImage(_ZImage(img, job.xMin, job.xMax, job.yMin, job.yMax));
      }
    });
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
    final c = _cur.controller;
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
    final c = _cur.controller;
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
    if (k == 'C' || k == '⌫') {
      Haptics.op();
    } else if (k.length == 1 && '÷×-+^'.contains(k)) {
      Haptics.op();
    } else {
      Haptics.key();
    }
    setState(() {
      switch (k) {
        case '⌫':
          _backspace();
        case 'C':
          _cur.controller.clear();
        case 'x²' || 'z²':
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
      setState(() => _trace = _traceFor(best!.curve, best.x, best.y));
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
        () => _trace = bestCurve == null ? null : _traceFor(bestCurve, x, bestY));
  }

  /// z-plane tap: snap to a zero or pole, else read f at that point.
  void _onTapPlane(Offset p) {
    if (_size.width <= 0 || _size.height <= 0) return;
    double px(double x) => (x - _xMin) / (_xMax - _xMin) * _size.width;
    double py(double y) => (_yMax - y) / (_yMax - _yMin) * _size.height;

    Complex? best;
    var bestDist = 22.0;
    for (final c in [..._zZeros, ..._zPoles]) {
      final d = (Offset(px(c.re), py(c.im)) - p).distance;
      if (d < bestDist) {
        bestDist = d;
        best = c;
      }
    }
    final z = best ??
        Complex(_xMin + p.dx / _size.width * (_xMax - _xMin),
            _yMax - p.dy / _size.height * (_yMax - _yMin));
    setState(() => _zTrace = z);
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
          backgroundColor: Pal.cell,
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
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final Widget body;
    if (landscape) {
      // Graph on the left, keypad on the right.
      body = Column(
        children: [
          _header(scheme),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      _functionRows(scheme),
                      Expanded(child: _graph(scheme)),
                      _info(scheme),
                    ],
                  ),
                ),
                if (_showPad)
                  SizedBox(
                    width: 340,
                    child: SingleChildScrollView(child: _keypad(scheme)),
                  ),
              ],
            ),
          ),
        ],
      );
    } else {
      body = Column(
        children: [
          _header(scheme),
          _functionRows(scheme),
          Expanded(child: _graph(scheme)),
          _info(scheme),
          if (_showPad) _keypad(scheme),
        ],
      );
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(child: body),
    );
  }

  Widget _iconBtn({
    required String tooltip,
    required Widget icon,
    VoidCallback? onPressed,
    Color? color,
  }) {
    return IconButton(
      tooltip: tooltip,
      icon: icon,
      color: color,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    );
  }

  Widget _header(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
      child: Row(
        children: [
          _iconBtn(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
          const Spacer(),
          if (!_plane) ...[
            _iconBtn(
              tooltip: 'Add function',
              color: scheme.primary,
              icon: const Icon(Icons.add),
              onPressed: _fns.length < _curveColors.length
                  ? () => setState(_addFunction)
                  : null,
            ),
            _iconBtn(
              tooltip: 'Integral',
              color: scheme.primary,
              icon: const Text('∫', style: TextStyle(fontSize: 24)),
              onPressed: _integralDialog,
            ),
          ],
          if (_plane)
            _iconBtn(
              tooltip: 'Unit circle',
              color: _unitCircle ? scheme.primary : null,
              icon: const Icon(Icons.circle_outlined),
              onPressed: () => setState(() => _unitCircle = !_unitCircle),
            ),
          _iconBtn(
            tooltip: _showPad ? 'Hide keypad' : 'Show keypad',
            icon: Icon(_showPad ? Icons.keyboard_hide : Icons.keyboard),
            onPressed: () => setState(() => _showPad = !_showPad),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert),
            style: IconButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(36, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onSelected: (v) {
              if (v == 'reset') setState(() => _replot(resetView: true));
              if (v == 'table') _tableSheet();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'reset', child: Text('Reset view')),
              if (!_plane)
                const PopupMenuItem(
                    value: 'table', child: Text('Table of values')),
            ],
          ),
          const SizedBox(width: 4),
          ActionChip(
            visualDensity: VisualDensity.compact,
            labelPadding: const EdgeInsets.symmetric(horizontal: 2),
            label: Text(_plane ? 'f(z)' : 'y(x)'),
            onPressed: () => setState(_switchMode),
          ),
          const SizedBox(width: 4),
          ActionChip(
            visualDensity: VisualDensity.compact,
            labelPadding: const EdgeInsets.symmetric(horizontal: 2),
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

  Widget _functionRows(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
      child: Column(
        children: _plane
            ? [
                _fieldRow(_zFn,
                    color: scheme.primary, prefix: 'f(z) = ', hint: 'z^2+1'),
              ]
            : [
                for (var i = 0; i < _fns.length; i++)
                  _fieldRow(
                    _fns[i],
                    color: _curveColors[i],
                    prefix: 'f${i + 1}(x) = ',
                    hint: i == 0 ? 'x^2-4' : '',
                    autofocus: i == 0 && widget.initialExpression.isEmpty,
                    onRemove: _fns.length > 1
                        ? () => setState(() => _removeFunction(i))
                        : null,
                  ),
              ],
      ),
    );
  }

  Widget _fieldRow(
    _Fn f, {
    required Color color,
    required String prefix,
    String hint = '',
    bool autofocus = false,
    VoidCallback? onRemove,
  }) {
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
              autofocus: autofocus,
              keyboardType: TextInputType.none, // use the keypad below
              showCursor: true,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 20),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Pal.input,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                prefixText: prefix,
                prefixStyle: TextStyle(color: color, fontSize: 20),
                hintText: hint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Pal.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: color, width: 2),
                ),
              ),
              onChanged: (_) => setState(_replot),
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 20),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }

  Widget _graph(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: LayoutBuilder(
        builder: (context, box) {
          _size = Size(box.maxWidth, box.maxHeight);
          if (_plane && _size != _zSize) {
            _zSize = _size;
            _equalize();
            WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleZ(0));
          }

          final CustomPainter painter;
          final List<String> errors;
          if (_plane) {
            painter = _PlanePainter(
              img: _zImg,
              zeros: _zZeros,
              poles: _zPoles,
              xMin: _xMin,
              xMax: _xMax,
              yMin: _yMin,
              yMax: _yMax,
              unitCircle: _unitCircle,
              trace: _zTrace,
            );
            errors = [if (_zFn.active && _zError != null) _zError!];
          } else {
            final curves = [
              for (var i = 0; i < _fns.length; i++)
                if (_fns[i].ok) _Curve(_fns[i].plot, _curveColors[i]),
            ];
            final g = _integral;
            _Shade? shade;
            if (g != null && g.curve < _fns.length && _fns[g.curve].ok) {
              shade =
                  _Shade(_fns[g.curve].plot, _curveColors[g.curve], g.a, g.b);
            }
            errors = [
              for (var i = 0; i < _fns.length; i++)
                if (_fns[i].active && _fns[i].error != null)
                  _fns.length > 1
                      ? 'f${i + 1}: ${_fns[i].error}'
                      : _fns[i].error!,
            ];
            painter = _GraphPainter(
              curves: curves,
              points: _points,
              xMin: _xMin,
              xMax: _xMax,
              yMin: _yMin,
              yMax: _yMax,
              shade: shade,
              trace: _trace,
            );
          }

          return ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onScaleEnd: (_) {
                if (_plane) {
                  _scheduleZ(60);
                } else {
                  setState(_refreshPoints);
                }
              },
              onTapUp: (d) =>
                  _plane ? _onTapPlane(d.localPosition) : _onTap(d.localPosition),
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: painter)),
                  if (_plane && !_zFn.active)
                    const Positioned.fill(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Enter f(z), for example (z-1)÷(z^2+0.25)',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF8A8A94)),
                          ),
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

  Widget _info(ColorScheme scheme) =>
      _plane ? _planeInfo(scheme) : _realInfo();

  Widget _planeInfo(ColorScheme scheme) {
    final lines = <Widget>[];
    final z = _zTrace;
    if (z != null) {
      final w = _zPlot.at(z);
      lines.add(_infoLine(Pal.text, 'z = ${_c(z)}'));
      if (w == null) {
        lines.add(_infoLine(scheme.primary, 'f(z) is undefined here'));
      } else {
        final a = _degrees ? w.arg * 180 / math.pi : w.arg;
        lines.add(_infoLine(
          scheme.primary,
          'f(z) = ${_c(w)}    |f| = ${_num(w.abs)}    ∠ ${_num(a)}${_degrees ? '°' : ''}',
        ));
      }
    }
    if (_unitCircle && _zPoles.isNotEmpty) {
      final out = _zPoles.where((p) => p.abs >= 1 - 1e-9).length;
      lines.add(_infoLine(
        const Color(0xFFFF5252),
        out == 0
            ? 'All poles in view are inside |z| = 1'
            : '$out pole(s) on or outside |z| = 1',
      ));
    }
    final chips = <Widget>[
      for (final p in _zZeros.take(20))
        ActionChip(
          avatar: const Icon(Icons.circle_outlined, size: 12),
          label: Text('zero  ${_c(p)}', style: const TextStyle(fontSize: 13)),
          backgroundColor: Pal.cell,
          side: BorderSide.none,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: () => setState(() => _zTrace = p),
        ),
      for (final p in _zPoles.take(20))
        ActionChip(
          avatar: const Icon(Icons.close, size: 12),
          label: Text('pole  ${_c(p)}', style: const TextStyle(fontSize: 13)),
          backgroundColor: Pal.cell,
          side: BorderSide.none,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: () => setState(() => _zTrace = p),
        ),
    ];
    if (lines.isEmpty && chips.isEmpty) return const SizedBox(height: 6);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 104),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...lines,
            if (chips.isNotEmpty) Wrap(spacing: 6, children: chips),
          ],
        ),
      ),
    );
  }

  Widget _realInfo() {
    final lines = <Widget>[];
    final t = _trace;
    if (t != null && t.curve < _fns.length) {
      final label = _multi ? 'f${t.curve + 1}    ' : '';
      lines.add(_infoLine(_curveColors[t.curve],
          '${label}x = ${_num(t.x)}    y = ${_num(t.y)}'));
      if (t.slope != null) {
        lines.add(_infoLine(_curveColors[t.curve],
            "f'(x) = ${_num(t.slope!)}    tangent: y = ${_tangent(t)}"));
      }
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
      avatar: Icon(Icons.circle, size: 10, color: Pal.dark || p.kind != PointKind.root ? _kindColor(p.kind) : Colors.black),
      label: Text(text, style: const TextStyle(fontSize: 13)),
      backgroundColor: Pal.cell,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onPressed: () => setState(() => _trace = _traceFor(p.curve, p.x, p.y)),
    );
  }

  Widget _keypad(ColorScheme scheme) {
    final rows = _plane ? _planePadRows : _padRows;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in rows)
            Row(
              children: [
                for (final k in row)
                  Expanded(
                    flex: (k == '0' || k == 'x²' || k == 'z²') ? 2 : 1,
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
      bg = Pal.keyAlt;
      fg = scheme.primary;
    } else if (isDigit) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.onSurface;
    } else if (isArc) {
      bg = Pal.arcBg;
      fg = Pal.sciFg;
      side = BorderSide(color: Pal.arcBorder, width: 1);
    } else {
      bg = Pal.cell;
      fg = Pal.sciFg;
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
  _Trace _traceFor(int curve, double x, double y) {
    final m = _fns[curve].plot.derivative(x);
    return _Trace(curve, x, y, m.isFinite ? m : null);
  }

  String _tangent(_Trace t) {
    final m = t.slope!;
    final b = t.y - m * t.x;
    if (b.abs() < 1e-9) return '${_num(m)}x';
    return '${_num(m)}x ${b < 0 ? '-' : '+'} ${_num(b.abs())}';
  }
  void _tableSheet() {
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
    final step0 = _niceStep((_xMax - _xMin) / 20);
    final startCtl =
        TextEditingController(text: _num((_xMin / step0).ceil() * step0));
    final stepCtl = TextEditingController(text: _num(step0));

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          double? x0, dx;
          try {
            x0 = Calculator.evaluate(startCtl.text, vars: widget.vars);
            dx = Calculator.evaluate(stepCtl.text, vars: widget.vars);
          } on FormatException {
            x0 = null;
          }
          final f = _fns[sel].plot;
          Widget cell(String s, {bool head = false}) => Expanded(
                child: Text(s,
                    style: TextStyle(
                        fontSize: 15,
                        color: head ? const Color(0xFF8A8A94) : null)),
              );
          return SafeArea(
            child: Padding(
              padding:
                  EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.75,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ListTile(
                      title: Text('Table of values',
                          style: TextStyle(fontSize: 20)),
                    ),
                    if (choices.length > 1)
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final i in choices)
                            ChoiceChip(
                              label: Text('f${i + 1}'),
                              selected: sel == i,
                              onSelected: (_) => setSheet(() => sel = i),
                            ),
                        ],
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: startCtl,
                              autocorrect: false,
                              decoration:
                                  const InputDecoration(labelText: 'Start x'),
                              onChanged: (_) => setSheet(() {}),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: stepCtl,
                              autocorrect: false,
                              decoration:
                                  const InputDecoration(labelText: 'Step'),
                              onChanged: (_) => setSheet(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Row(children: [
                        cell('x', head: true),
                        cell('f(x)', head: true),
                        cell("f'(x)", head: true),
                      ]),
                    ),
                    if (x0 == null || dx == null)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Invalid start or step'),
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: 25,
                          itemBuilder: (_, i) {
                            final x = x0! + i * dx!;
                            final y = f.at(x);
                            final d = f.derivative(x);
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 3),
                              child: Row(children: [
                                cell(_num(x)),
                                cell(y.isFinite ? _num(y) : '—'),
                                cell(d.isFinite ? _num(d) : '—'),
                              ]),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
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

double _round6(double v) =>
    v.abs() < 1e-9 ? 0 : double.parse(v.toStringAsPrecision(6));

String _c(Complex z) =>
    Calculator.formatComplex(Complex(_round6(z.re), _round6(z.im)));

Color _kindColor(PointKind k) => switch (k) {
      PointKind.root => Colors.white,
      PointKind.max => const Color(0xFFFFD54F),
      PointKind.min => const Color(0xFF4DD0E1),
      PointKind.yIntercept => const Color(0xFF9E9E9E),
      PointKind.intersection => const Color(0xFFFF5252),
    };

/// 1, 2 or 5 times a power of ten, close to [raw].
double _niceStep(double raw) {
  final mag = math.pow(10.0, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / mag;
  final nice = f <= 1 ? 1 : (f <= 2 ? 2 : (f <= 5 ? 5 : 10));
  return nice * mag;
}

void _label(Canvas canvas, String s, Offset at, {bool overlay = false}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        color: overlay ? Colors.white : const Color(0xFF8A8A94),
        fontSize: 11,
        shadows: overlay
            ? const [Shadow(blurRadius: 3, color: Colors.black)]
            : null,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, at);
}

/// Grid, axes and numbers. [overlay] is for drawing on top of the colour image.
void _drawGrid(Canvas canvas, Size size, double xMin, double xMax, double yMin,
    double yMax,
    {bool overlay = false}) {
  final w = size.width, h = size.height;
  double px(double x) => (x - xMin) / (xMax - xMin) * w;
  double py(double y) => (yMax - y) / (yMax - yMin) * h;

  final grid = Paint()
    ..color = (overlay ? const Color(0x33FFFFFF) : const Color(0xFF1E1E24))
    ..strokeWidth = 1;
  final axis = Paint()
    ..color = (overlay ? const Color(0xCCFFFFFF) : const Color(0xFF6A6A74))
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
    if (k != 0) {
      _label(canvas, Calculator.format(v), Offset(x + 3, labelY),
          overlay: overlay);
    }
  }
  for (var k = (yMin / yStep).ceil(); k * yStep <= yMax; k++) {
    final v = k * yStep;
    final y = py(v);
    canvas.drawLine(Offset(0, y), Offset(w, y), k == 0 ? axis : grid);
    if (k != 0) {
      _label(canvas, Calculator.format(v), Offset(labelX, y - 15),
          overlay: overlay);
    }
  }
  if (overlay) {
    _label(canvas, 'Re',
        Offset(w - 22, math.min(math.max(py(0) - 16, 2.0), h - 16)),
        overlay: true);
    _label(canvas, 'Im',
        Offset(math.min(math.max(px(0) + 6, 2.0), w - 22), 4),
        overlay: true);
  }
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
    _drawGrid(canvas, size, xMin, xMax, yMin, yMax);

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
      final m = t.slope;
      if (m != null) {
        double sy(double x) =>
            py(t.y + m * (x - t.x)).clamp(-1e5, 1e5).toDouble();
        canvas.drawLine(
          Offset(px(xMin), sy(xMin)),
          Offset(px(xMax), sy(xMax)),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.55)
            ..strokeWidth = 1.5,
        );
      }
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

class _PlanePainter extends CustomPainter {
  _PlanePainter({
    required this.img,
    required this.zeros,
    required this.poles,
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.unitCircle,
    this.trace,
  });

  final _ZImage? img;
  final List<Complex> zeros;
  final List<Complex> poles;
  final double xMin, xMax, yMin, yMax;
  final bool unitCircle;
  final Complex? trace;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0) return;
    double px(double x) => (x - xMin) / (xMax - xMin) * w;
    double py(double y) => (yMax - y) / (yMax - yMin) * h;
    bool visible(Complex z) =>
        z.re >= xMin && z.re <= xMax && z.im >= yMin && z.im <= yMax;

    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF111114));

    // The image is drawn where its own window lies in the current view, so it
    // follows pan and zoom gestures until the next one is ready.
    final im = img;
    if (im != null) {
      final src = Rect.fromLTWH(
          0, 0, im.image.width.toDouble(), im.image.height.toDouble());
      final dst = Rect.fromLTRB(
          px(im.xMin), py(im.yMax), px(im.xMax), py(im.yMin));
      canvas.drawImageRect(
          im.image, src, dst, Paint()..filterQuality = FilterQuality.medium);
    }

    _drawGrid(canvas, size, xMin, xMax, yMin, yMax, overlay: true);

    if (unitCircle) {
      final rect = Rect.fromCenter(
        center: Offset(px(0), py(0)),
        width: 2 * (px(1) - px(0)),
        height: 2 * (py(0) - py(1)),
      );
      canvas.drawOval(
        rect,
        Paint()
          ..color = const Color(0x88000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      canvas.drawOval(
        rect,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }

    // Zeros: circles.
    for (final z in zeros) {
      if (!visible(z)) continue;
      final c = Offset(px(z.re), py(z.im));
      canvas.drawCircle(c, 8, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(
        c,
        6,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    // Poles: crosses.
    final dark = Paint()
      ..color = const Color(0xFF111114)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final white = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (final z in poles) {
      if (!visible(z)) continue;
      final c = Offset(px(z.re), py(z.im));
      for (final p in [dark, white]) {
        canvas.drawLine(c + const Offset(-6, -6), c + const Offset(6, 6), p);
        canvas.drawLine(c + const Offset(-6, 6), c + const Offset(6, -6), p);
      }
    }

    // Trace marker.
    final t = trace;
    if (t != null && visible(t)) {
      final c = Offset(px(t.re), py(t.im));
      final line = Paint()
        ..color = const Color(0x99FFFFFF)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, h), line);
      canvas.drawLine(Offset(0, c.dy), Offset(w, c.dy), line);
      canvas.drawCircle(c, 8, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(c, 6, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _PlanePainter old) => true;
}