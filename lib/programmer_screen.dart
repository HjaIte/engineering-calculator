import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'bitcalc.dart';

class ProgrammerScreen extends StatefulWidget {
  const ProgrammerScreen({super.key});

  @override
  State<ProgrammerScreen> createState() => _ProgrammerScreenState();
}

class _ProgrammerScreenState extends State<ProgrammerScreen> {
  static const _rows = [
    ['A', 'B', 'C', 'D', 'E', 'F'],
    ['0x', '0b', '0o', '<<', '>>', '⌫'],
    ['7', '8', '9', '&', '|', 'CLR'],
    ['4', '5', '6', '^', '~', '('],
    ['1', '2', '3', '+', '-', ')'],
    ['0', '*', '/', '%'],
  ];

  final _ctl = TextEditingController();
  int _bits = 32;
  bool _signed = true;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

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
        case 'CLR':
          _ctl.clear();
        default:
          _insert(k);
      }
    });
  }

  void _copy(String s) {
    Clipboard.setData(ClipboardData(text: s));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied $s'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Widget _line(String label, String value, String copy) {
    return InkWell(
      onTap: () => _copy(copy),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 74,
              child: Text(label,
                  style: const TextStyle(
                      color: Color(0xFF8A8A94), fontSize: 14)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 17, fontFamily: 'monospace')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final calc = BitCalc(bits: _bits, signed: _signed);
    BigInt? v;
    String? err;
    if (_ctl.text.trim().isNotEmpty) {
      try {
        v = calc.evaluate(_ctl.text);
      } on FormatException catch (e) {
        err = e.message;
      }
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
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
                  const Spacer(),
                  for (final b in const [8, 16, 32, 64])
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('$b'),
                        selected: _bits == b,
                        onSelected: (_) => setState(() => _bits = b),
                      ),
                    ),
                  const SizedBox(width: 8),
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(_signed ? 'signed' : 'unsigned'),
                    onPressed: () => setState(() => _signed = !_signed),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                controller: _ctl,
                autofocus: true,
                keyboardType: TextInputType.none,
                showCursor: true,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontSize: 24, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFF1A1A1F),
                  hintText: '0xFF & 0b1010',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: v != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _line('HEX', '0x${calc.hex(v)}', calc.hex(v)),
                          _line('DEC', calc.wrap(v).toString(),
                              calc.wrap(v).toString()),
                          _line(
                              _signed ? 'unsigned' : 'signed',
                              _signed
                                  ? calc.pattern(v).toString()
                                  : calc.asSigned(v).toString(),
                              _signed
                                  ? calc.pattern(v).toString()
                                  : calc.asSigned(v).toString()),
                          _line('OCT', '0o${calc.oct(v)}', calc.oct(v)),
                          _line('BIN', calc.bin(v),
                              calc.bin(v).replaceAll(' ', '')),
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text('Tap a line to copy it',
                                style: TextStyle(
                                    fontSize: 12, color: Color(0xFF8A8A94))),
                          ),
                        ],
                      )
                    : Text(
                        err ??
                            'Literals: 0x1F  0b1010  0o17  or plain decimal.\n'
                                'Operators: + - * / %  << >>  & ^ |  ~',
                        style: TextStyle(
                          color: err != null
                              ? scheme.error
                              : const Color(0xFF8A8A94),
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: Column(
                children: [
                  for (final row in _rows)
                    Row(
                      children: [
                        for (final k in row)
                          Expanded(
                            flex: k == '0' ? 3 : 1,
                            child: _key(k, scheme),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _key(String k, ColorScheme scheme) {
    final isDigit = k.length == 1 && '0123456789'.contains(k);
    final isHex = k.length == 1 && 'ABCDEF'.contains(k);
    final Color bg;
    final Color fg;
    if (k == '⌫' || k == 'CLR') {
      bg = const Color(0xFF25252A);
      fg = scheme.primary;
    } else if (isDigit) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.onSurface;
    } else if (isHex) {
      bg = const Color(0xFF2B1A08);
      fg = const Color(0xFFFFB74D);
    } else {
      bg = const Color(0xFF1A1A1F);
      fg = const Color(0xFFFFB74D);
    }
    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: SizedBox(
        height: 46,
        child: FilledButton(
          onPressed: () => _onKey(k),
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            padding: EdgeInsets.zero,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(k, style: TextStyle(fontSize: isDigit ? 20 : 17)),
        ),
      ),
    );
  }
}