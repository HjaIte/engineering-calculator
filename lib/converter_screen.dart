import 'package:flutter/material.dart';

import 'calculator.dart';
import 'units.dart';

class ConverterScreen extends StatefulWidget {
  const ConverterScreen({super.key});

  @override
  State<ConverterScreen> createState() => _ConverterScreenState();
}

class _ConverterScreenState extends State<ConverterScreen> {
  int _cat = 0, _from = 0, _to = 1;
  final _ctl = TextEditingController(text: '1');

  UnitCategory get _c => unitCategories[_cat];

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  String _fmt(double v) {
    if (v.isNaN || v.isInfinite) return '—';
    if (v == 0) return '0';
    if (v.abs() >= 1e9 || v.abs() < 1e-4) {
      return Calculator.formatEngineering(v, sig: 7);
    }
    return Calculator.format(double.parse(v.toStringAsPrecision(10)));
  }

  Widget _drop(int value, ValueChanged<int> onChanged) {
    return DropdownButton<int>(
      value: value,
      isExpanded: true,
      underline: const SizedBox(),
      dropdownColor: const Color(0xFF1A1A1F),
      items: [
        for (var i = 0; i < _c.units.length; i++)
          DropdownMenuItem(
            value: i,
            child: Text('${_c.units[i].symbol}  ${_c.units[i].name}',
                overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) setState(() => onChanged(v));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    double? x;
    String? error;
    try {
      x = Calculator.evaluate(_ctl.text);
    } on FormatException catch (e) {
      error = e.message;
    }
    final base = x == null ? null : _c.units[_from].toBase(x);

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
                  const Text('Unit converter', style: TextStyle(fontSize: 20)),
                ],
              ),
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (var i = 0; i < unitCategories.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(unitCategories[i].name),
                        selected: _cat == i,
                        onSelected: (_) => setState(() {
                          _cat = i;
                          _from = 0;
                          _to = 1;
                        }),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: TextField(
                controller: _ctl,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontSize: 24),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF1A1A1F),
                  hintText: '1   or   4.7k',
                  errorText: error,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(child: _drop(_from, (v) => _from = v)),
                  IconButton(
                    tooltip: 'Swap',
                    icon: Icon(Icons.swap_horiz, color: scheme.primary),
                    onPressed: () => setState(() {
                      final t = _from;
                      _from = _to;
                      _to = t;
                    }),
                  ),
                  Expanded(child: _drop(_to, (v) => _to = v)),
                ],
              ),
            ),
            if (base != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${_fmt(_c.units[_to].fromBase(base))} ${_c.units[_to].symbol}',
                    style: TextStyle(fontSize: 30, color: scheme.primary),
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: base == null
                  ? const SizedBox()
                  : ListView.builder(
                      itemCount: _c.units.length,
                      itemBuilder: (_, i) {
                        final u = _c.units[i];
                        return ListTile(
                          dense: true,
                          selected: i == _to,
                          title: Text('${_fmt(u.fromBase(base))} ${u.symbol}'),
                          subtitle: Text(u.name),
                          onTap: () => setState(() => _to = i),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}