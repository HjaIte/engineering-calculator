import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'calculator.dart';
import 'efield.dart';

class EFieldScreen extends StatefulWidget {
  const EFieldScreen({super.key});

  @override
  State<EFieldScreen> createState() => _EFieldScreenState();
}

class _EFieldScreenState extends State<EFieldScreen> {
  final List<Charge> _charges = [Charge(-2, 0, 1), Charge(2, 0, -1)];
  int? _sel;
  Offset? _probe;
  double _cx = 0, _cy = 0, _ppu = 0; // view centre (m) and pixels per metre
  Size _size = Size.zero;
  bool _lines = true, _eq = false, _map = true;

  // Gesture state.
  double _ppu0 = 1;
  Offset _wp0 = Offset.zero;
  int? _drag;

  Offset _toWorld(Offset p) => Offset(
        _cx + (p.dx - _size.width / 2) / _ppu,
        _cy - (p.dy - _size.height / 2) / _ppu,
      );

  Offset _toScreen(double x, double y) => Offset(
        _size.width / 2 + (x - _cx) * _ppu,
        _size.height / 2 - (y - _cy) * _ppu,
      );

  int? _hit(Offset p) {
    int? best;
    var bestD = 28.0;
    for (var i = 0; i < _charges.length; i++) {
      final d = (_toScreen(_charges[i].x, _charges[i].y) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  void _onScaleStart(ScaleStartDetails d) {
    if (_size.isEmpty || _ppu <= 0) return;
    _ppu0 = _ppu;
    _wp0 = _toWorld(d.localFocalPoint);
    _drag = d.pointerCount == 1 ? _hit(d.localFocalPoint) : null;
    if (_drag != null) setState(() => _sel = _drag);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (_size.isEmpty || _ppu <= 0) return;
    final drag = _drag;
    if (drag != null) {
      final w = _toWorld(d.localFocalPoint);
      setState(() {
        _charges[drag].x = w.dx;
        _charges[drag].y = w.dy;
      });
      return;
    }
    final ppu = (_ppu0 * d.scale).clamp(2.0, 20000.0).toDouble();
    setState(() {
      _ppu = ppu;
      _cx = _wp0.dx - (d.localFocalPoint.dx - _size.width / 2) / ppu;
      _cy = _wp0.dy + (d.localFocalPoint.dy - _size.height / 2) / ppu;
    });
  }

  void _onTap(Offset p) {
    if (_size.isEmpty || _ppu <= 0) return;
    final i = _hit(p);
    setState(() {
      if (i != null) {
        _sel = i;
      } else {
        _sel = null;
        _probe = _toWorld(p);
      }
    });
  }

  void _add(double q) {
    if (_charges.length >= 12) return;
    final spacing = _ppu > 0 ? _size.width / _ppu / 8 : 1.0;
    final n = _charges.length;
    setState(() {
      _charges.add(Charge(_cx + (n % 5 - 2) * spacing, _cy, q));
      _sel = _charges.length - 1;
    });
  }

  void _preset(List<Charge> cs) {
    setState(() {
      _charges
        ..clear()
        ..addAll(cs);
      _sel = null;
      _probe = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Text('Electric field', style: TextStyle(fontSize: 20)),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: LayoutBuilder(
                  builder: (context, box) {
                    _size = Size(box.maxWidth, box.maxHeight);
                    if (_ppu == 0 && _size.width > 0) _ppu = _size.width / 12;
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: _onScaleStart,
                        onScaleUpdate: _onScaleUpdate,
                        onTapUp: (d) => _onTap(d.localPosition),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _FieldPainter(
                                  charges: _charges,
                                  cx: _cx,
                                  cy: _cy,
                                  ppu: _ppu,
                                  lines: _lines,
                                  eq: _eq,
                                  map: _map,
                                  sel: _sel,
                                  probe: _probe,
                                ),
                              ),
                            ),
                            if (_charges.isEmpty)
                              const Positioned.fill(
                                child: Center(
                                  child: Text(
                                    'Add a charge with the buttons below',
                                    style:
                                        TextStyle(color: Color(0xFF9A9AA4)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 210),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: _controls(scheme),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(ColorScheme scheme) {
    final sel = _sel;
    final probe = _probe;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('Field lines'),
              selected: _lines,
              onSelected: (v) => setState(() => _lines = v),
            ),
            FilterChip(
              label: const Text('Equipotentials'),
              selected: _eq,
              onSelected: (v) => setState(() => _eq = v),
            ),
            FilterChip(
              label: const Text('Colour map'),
              selected: _map,
              onSelected: (v) => setState(() => _map = v),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.add, size: 16),
              label: const Text('Positive'),
              onPressed: () => _add(1),
            ),
            ActionChip(
              avatar: const Icon(Icons.remove, size: 16),
              label: const Text('Negative'),
              onPressed: () => _add(-1),
            ),
            ActionChip(
              label: const Text('Dipole'),
              onPressed: () => _preset([Charge(-2, 0, 1), Charge(2, 0, -1)]),
            ),
            ActionChip(
              label: const Text('Two +'),
              onPressed: () => _preset([Charge(-2, 0, 1), Charge(2, 0, 1)]),
            ),
            ActionChip(
              label: const Text('Clear'),
              onPressed: () => _preset([]),
            ),
          ],
        ),
        if (sel != null && sel < _charges.length)
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: _charges[sel].q.clamp(-10.0, 10.0).toDouble(),
                  min: -10,
                  max: 10,
                  divisions: 40,
                  label: '${Calculator.format(_charges[sel].q)} µC',
                  onChanged: (v) => setState(() => _charges[sel].q = v),
                ),
              ),
              SizedBox(
                width: 70,
                child: Text('${Calculator.format(_charges[sel].q)} µC'),
              ),
              IconButton(
                tooltip: 'Delete charge',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() {
                  _charges.removeAt(sel);
                  _sel = null;
                }),
              ),
            ],
          ),
        if (probe != null) ..._probeInfo(probe, scheme),
        const SizedBox(height: 4),
        const Text(
          'Drag a charge to move it, drag empty space to pan, pinch to zoom, '
          'tap to read E and V. Grid is in metres, charges in µC.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  List<Widget> _probeInfo(Offset p, ColorScheme scheme) {
    final e = fieldAt(_charges, p.dx, p.dy, soft: 1e-6);
    final v = potentialAt(_charges, p.dx, p.dy, soft: 1e-6);
    String si(double x) => x.isFinite ? Calculator.formatSI(x) : '—';
    return [
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'at (${Calculator.format(double.parse(p.dx.toStringAsPrecision(4)))}, '
          '${Calculator.format(double.parse(p.dy.toStringAsPrecision(4)))}) m',
          style: const TextStyle(fontSize: 13),
        ),
      ),
      Text(
        'E = ${si(e.mag)}V/m  ∠ ${e.angleDeg.toStringAsFixed(1)}°',
        style: TextStyle(fontSize: 18, color: scheme.primary),
      ),
      Text(
        'V = ${si(v)}V',
        style: TextStyle(fontSize: 18, color: scheme.primary),
      ),
    ];
  }
}

// ------------------------------------------------------------------ painter

void _text(Canvas canvas, String s, Offset at,
    {Color color = const Color(0xFF9A9AA4), double size = 11}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, at);
}

Color _vColor(double v, double vref) {
  final s = v / (v.abs() + vref);
  final base =
      s >= 0 ? const Color(0xFFFF5252) : const Color(0xFF448AFF);
  return Color.lerp(const Color(0xFF111114), base, s.abs() * 0.85)!;
}

class _FieldPainter extends CustomPainter {
  _FieldPainter({
    required this.charges,
    required this.cx,
    required this.cy,
    required this.ppu,
    required this.lines,
    required this.eq,
    required this.map,
    required this.sel,
    required this.probe,
  });

  final List<Charge> charges;
  final double cx, cy, ppu;
  final bool lines, eq, map;
  final int? sel;
  final Offset? probe;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0 || ppu <= 0) return;
    Offset s(double x, double y) =>
        Offset(w / 2 + (x - cx) * ppu, h / 2 - (y - cy) * ppu);
    final xMin = cx - w / 2 / ppu, xMax = cx + w / 2 / ppu;
    final yMin = cy - h / 2 / ppu, yMax = cy + h / 2 / ppu;

    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF111114));

    final active = [
      for (final c in charges)
        if (c.q != 0) c,
    ];

    PotentialGrid? grid;
    var vref = 1.0;
    if ((map || eq) && active.isNotEmpty) {
      const nx = 110;
      final ny = math.max(2, (nx * h / w).round());
      grid = potentialGrid(active,
          xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax, nx: nx, ny: ny);
      vref = referenceV(grid);
    }

    // Colour map of the potential.
    if (map && grid != null) {
      final cellW = grid.dx * ppu + 1, cellH = grid.dy * ppu + 1;
      final p = Paint();
      final m = grid.nx + 1;
      for (var j = 0; j <= grid.ny; j++) {
        for (var i = 0; i <= grid.nx; i++) {
          p.color = _vColor(grid.v[j * m + i], vref);
          canvas.drawRect(
            Rect.fromCenter(
              center: s(grid.xMin + i * grid.dx, grid.yMin + j * grid.dy),
              width: cellW,
              height: cellH,
            ),
            p,
          );
        }
      }
    }

    // Grid in metres.
    final step = niceStep((xMax - xMin) / 8);
    final gridPaint = Paint()
      ..color = const Color(0x22FFFFFF)
      ..strokeWidth = 1;
    for (var k = (xMin / step).ceil(); k * step <= xMax; k++) {
      final x = s(k * step, 0).dx;
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
      _text(canvas, Calculator.format(k * step), Offset(x + 3, h - 14));
    }
    for (var k = (yMin / step).ceil(); k * step <= yMax; k++) {
      final y = s(0, k * step).dy;
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
      _text(canvas, Calculator.format(k * step), Offset(3, y - 14));
    }

    // Equipotential lines.
    if (eq && grid != null) {
      for (final c in contours(grid, contourLevels(vref))) {
        final path = Path();
        for (var k = 0; k + 1 < c.segments.length; k += 2) {
          final a = s(c.segments[k].dx, c.segments[k].dy);
          final b = s(c.segments[k + 1].dx, c.segments[k + 1].dy);
          path.moveTo(a.dx, a.dy);
          path.lineTo(b.dx, b.dy);
        }
        final col = c.level == 0
            ? Colors.white
            : (c.level > 0
                ? const Color(0xFFFFB74D)
                : const Color(0xFF4DD0E1));
        canvas.drawPath(
          path,
          Paint()
            ..color = col.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = c.level == 0 ? 1.8 : 1.1,
        );
      }
    }

    // Field lines with a direction arrow on each.
    if (lines && active.isNotEmpty) {
      final lp = Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      final arrow = Paint()..color = Colors.white;
      for (final pts in fieldLines(active,
          xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax)) {
        if (pts.length < 2) continue;
        final first = s(pts[0].dx, pts[0].dy);
        final path = Path()..moveTo(first.dx, first.dy);
        for (var k = 1; k < pts.length; k++) {
          final q = s(pts[k].dx, pts[k].dy);
          path.lineTo(q.dx, q.dy);
        }
        canvas.drawPath(path, lp);
        if (pts.length >= 6) {
          final mid = pts.length ~/ 2;
          final a = s(pts[mid - 1].dx, pts[mid - 1].dy);
          final b = s(pts[mid].dx, pts[mid].dy);
          final d = b - a;
          final len = d.distance;
          if (len > 0) {
            final u = d / len;
            final n = Offset(-u.dy, u.dx);
            final tip = b + u * 5;
            final p1 = b - u * 5 + n * 4;
            final p2 = b - u * 5 - n * 4;
            canvas.drawPath(
              Path()
                ..moveTo(tip.dx, tip.dy)
                ..lineTo(p1.dx, p1.dy)
                ..lineTo(p2.dx, p2.dy)
                ..close(),
              arrow,
            );
          }
        }
      }
    }

    // Charges.
    for (var i = 0; i < charges.length; i++) {
      final c = charges[i];
      final p = s(c.x, c.y);
      canvas.drawCircle(
        p,
        15,
        Paint()..color = i == sel ? Colors.white : const Color(0xFF111114),
      );
      canvas.drawCircle(
        p,
        13,
        Paint()
          ..color =
              c.q >= 0 ? const Color(0xFFE53935) : const Color(0xFF1E88E5),
      );
      final sign = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p + const Offset(-5, 0), p + const Offset(5, 0), sign);
      if (c.q >= 0) {
        canvas.drawLine(p + const Offset(0, -5), p + const Offset(0, 5), sign);
      }
      _text(canvas, '${Calculator.format(c.q)} µC', p + const Offset(-16, 16),
          color: Colors.white);
    }

    // Probe marker.
    final pr = probe;
    if (pr != null) {
      final c = s(pr.dx, pr.dy);
      canvas.drawCircle(c, 8, Paint()..color = const Color(0xFF111114));
      canvas.drawCircle(
        c,
        6,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FieldPainter old) => true;
}