import 'package:flutter/material.dart';

import 'calculator.dart';
import 'components.dart';
import 'app_theme.dart';

InputDecoration _dec(String label, {String? error, String? hint}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    errorText: error,
    filled: true,
    fillColor: Pal.panel,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );
}

class ComponentsScreen extends StatelessWidget {
  const ComponentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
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
                    const Text('Resistors & circuits',
                        style: TextStyle(fontSize: 20)),
                  ],
                ),
              ),
              const TabBar(
                tabs: [
                  Tab(text: 'E-series'),
                  Tab(text: 'Colour code'),
                  Tab(text: 'Circuits'),
                ],
              ),
              const Expanded(
                child: TabBarView(
                  children: [_ESeriesTab(), _ColourTab(), _CircuitsTab()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- E-series

class _ESeriesTab extends StatefulWidget {
  const _ESeriesTab();

  @override
  State<_ESeriesTab> createState() => _ESeriesTabState();
}

class _ESeriesTabState extends State<_ESeriesTab>
    with AutomaticKeepAliveClientMixin {
  final _ctl = TextEditingController(text: '4.8k');
  ESeries _series = ESeries.e24;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  String _pct(double v, double c) {
    final p = (c - v) / v * 100;
    return '${p >= 0 ? '+' : ''}${p.toStringAsFixed(2)} %';
  }

  Widget _card(String label, double v, double target, {bool big = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: const TextStyle(color: Color(0xFF8A8A94))),
          ),
          Text(
            Calculator.formatSI(v),
            style: TextStyle(
              fontSize: big ? 28 : 20,
              color: big ? scheme.primary : null,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 80,
            child: Text(_pct(target, v),
                textAlign: TextAlign.end,
                style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    double? v;
    Nearest? n;
    String? err;
    try {
        v = Calculator.evaluate(_ctl.text);
        n = nearestE(v, _series);
      } on FormatException catch (e) {
        err = e.message;
      } catch (_) {
        err = 'Value out of range';
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        TextField(
          controller: _ctl,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 22),
          decoration: _dec('Target value (any unit)', error: err, hint: '4.8k'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final s in ESeries.values)
              ChoiceChip(
                label: Text(s.name.toUpperCase()),
                selected: _series == s,
                onSelected: (_) => setState(() => _series = s),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (n != null && v != null) ...[
          _card('Closest', n.closest(v), v, big: true),
          _card('Next lower', n.below, v),
          _card('Next higher', n.above, v),
          const SizedBox(height: 6),
          const Text('Values in a decade',
              style: TextStyle(color: Color(0xFF8A8A94), fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final m in eMantissas(_series))
                Chip(
                  label: Text(m.toString(), style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: Pal.panel,
                  side: BorderSide.none,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------- colour code

class _ColourTab extends StatefulWidget {
  const _ColourTab();

  @override
  State<_ColourTab> createState() => _ColourTabState();
}

class _ColourTabState extends State<_ColourTab>
    with AutomaticKeepAliveClientMixin {
  static const _tolCycle = [1, 2, 5, 6, 7, 8, 10, 11];

  final _ctl = TextEditingController(text: '4.7k');
  bool _five = false;
  final List<int> _digits = [4, 7, 0];
  int _mult = 2;
  int _tol = 10;
  String? _note;

  int get _n => _five ? 3 : 2;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _fromText() {
    try {
      final v = Calculator.evaluate(_ctl.text);
      final b = bandsFor(v, digitCount: _n);
      setState(() {
        for (var i = 0; i < _n; i++) {
          _digits[i] = b.digits[i];
        }
        _mult = b.mult;
        _note = (b.rounded - v).abs() > v * 1e-6
            ? 'Rounded to ${Calculator.formatSI(b.rounded)}Ω'
            : null;
      });
    } on FormatException catch (e) {
      setState(() => _note = e.message);
    } catch (_) {
      setState(() => _note = 'Value out of range');
    }
  }

  void _tap(int slot) {
    setState(() {
      if (slot < 3) {
        _digits[slot] = (_digits[slot] + 1) % 10;
      } else if (slot == 3) {
        _mult = (_mult + 1) % 12;
      } else {
        final i = _tolCycle.indexOf(_tol);
        _tol = _tolCycle[(i + 1) % _tolCycle.length];
      }
      _ctl.text = Calculator.formatSI(ohmsFromBands(_digits.sublist(0, _n), _mult));
      _note = null;
    });
  }

  Widget _band(int slot, int idx) {
    return GestureDetector(
      onTap: () => _tap(slot),
      child: Container(
        width: 28,
        height: 78,
        decoration: BoxDecoration(
          color: Color(bandColors[idx].argb),
          border: Border.all(color: Colors.white24),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final digits = _digits.sublist(0, _n);
    final ohms = ohmsFromBands(digits, _mult);
    final slots = <(int, int)>[
      for (var i = 0; i < _n; i++) (i, digits[i]),
      (3, _mult),
      (4, _tol),
    ];
    final names = [for (final s in slots) bandColors[s.$2].name].join(' · ');

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        TextField(
          controller: _ctl,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 22),
          decoration: _dec('Resistance in Ω', hint: '4.7k'),
          onChanged: (_) => _fromText(),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('4 bands'),
              selected: !_five,
              onSelected: (_) {
                _five = false;
                _fromText();
              },
            ),
            ChoiceChip(
              label: const Text('5 bands'),
              selected: _five,
              onSelected: (_) {
                _five = true;
                _fromText();
              },
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(width: 36, height: 5, color: Colors.grey),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFC9A66B),
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < slots.length; i++) ...[
                    if (i == slots.length - 1) const SizedBox(width: 14),
                    if (i > 0) const SizedBox(width: 12),
                    _band(slots[i].$1, slots[i].$2),
                  ],
                ],
              ),
            ),
            Container(width: 36, height: 5, color: Colors.grey),
          ],
        ),
        const SizedBox(height: 6),
        const Center(
          child: Text('Tap a band to change its colour',
              style: TextStyle(fontSize: 12, color: Color(0xFF8A8A94))),
        ),
        const SizedBox(height: 18),
        Center(
          child: Text(
            '${Calculator.formatSI(ohms)}Ω  ±${toleranceByColor[_tol]}%',
            style: TextStyle(fontSize: 28, color: scheme.primary),
          ),
        ),
        const SizedBox(height: 6),
        Center(child: Text(names, style: const TextStyle(fontSize: 15))),
        if (_note != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Center(
              child: Text(_note!, style: TextStyle(color: scheme.error)),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- circuits

class _CircuitsTab extends StatefulWidget {
  const _CircuitsTab();

  @override
  State<_CircuitsTab> createState() => _CircuitsTabState();
}

class _CircuitsTabState extends State<_CircuitsTab>
    with AutomaticKeepAliveClientMixin {
  static const _spaced = {'dB', 'V/V', 'rad/s'};

  int _tool = 0;
  final Map<int, List<TextEditingController>> _ctls = {};

  @override
  bool get wantKeepAlive => true;

  List<TextEditingController> _controllers() {
    return _ctls.putIfAbsent(
      _tool,
      () => [
        for (final i in circuitTools[_tool].inputs)
          TextEditingController(text: i.initial),
      ],
    );
  }

  @override
  void dispose() {
    for (final list in _ctls.values) {
      for (final c in list) {
        c.dispose();
      }
    }
    super.dispose();
  }

  String _fmt(ToolOutput o) {
    if (!o.value.isFinite) return '—';
    final s = o.unit == 'dB'
        ? Calculator.format(double.parse(o.value.toStringAsPrecision(6)))
        : Calculator.formatSI(o.value);
    return _spaced.contains(o.unit) ? '$s ${o.unit}' : '$s${o.unit}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final tool = circuitTools[_tool];
    final ctls = _controllers();
    var outs = <ToolOutput>[];
    String? err;
    try {
      outs = tool.compute([for (final c in ctls) Calculator.evaluate(c.text)]);
    } on FormatException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'Value out of range';
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (var i = 0; i < circuitTools.length; i++)
              ChoiceChip(
                label: Text(circuitTools[i].name),
                selected: _tool == i,
                onSelected: (_) => setState(() => _tool = i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < tool.inputs.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: ctls[i],
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 20),
              decoration: _dec('${tool.inputs[i].label} (${tool.inputs[i].unit})'),
              onChanged: (_) => setState(() {}),
            ),
          ),
        if (err != null)
          Text(err, style: TextStyle(color: scheme.error, fontSize: 16)),
        for (final o in outs)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Pal.card,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(o.label,
                      style: const TextStyle(color: Color(0xFF8A8A94))),
                ),
                Text(_fmt(o),
                    style: TextStyle(fontSize: 22, color: scheme.primary)),
              ],
            ),
          ),
      ],
    );
  }
}