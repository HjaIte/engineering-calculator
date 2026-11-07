import 'package:flutter/material.dart';
import 'calculator.dart';

void main() => runApp(const CalculatorApp());

class CalculatorApp extends StatelessWidget {
  const CalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Engineering Calculator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      home: const CalculatorScreen(),
    );
  }
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String _expression = '';
  String _result = '';
  String? _fraction;
  bool _degrees = false;
  bool _engineering = false;

    static const _sciKeys = [
    ['sin(', 'cos(', 'tan(', '^'],
    ['asin(', 'acos(', 'atan(', '×10^'],
    ['ln(', '√(', 'π', 'log('],
  ];

  static const _keys = [
    ['C', '(', ')', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['0', '.', '⌫', '='],
  ];

  void _calculate() {
    if (_expression.isEmpty) return;
    try {
      final v = Calculator.evaluate(_expression, degrees: _degrees);
      _fraction = Calculator.toFraction(_expression, v);
      _result = _engineering
          ? Calculator.formatEngineering(v)
          : Calculator.format(v);
    } on FormatException catch (e) {
      _result = e.message;
      _fraction = null;
    }
  }

  void _onKey(String key) {
    setState(() {
      switch (key) {
        case 'C':
          _expression = '';
          _result = '';
          _fraction = null;
        case '⌫':
          if (_expression.isNotEmpty) {
            _expression = _expression.substring(0, _expression.length - 1);
          }
          _result = '';
          _fraction = null;
        case '=':
          _calculate();
        default:
          _expression += key;
          _result = '';
          _fraction = null;
      }
    });
  }

  Widget _buildKey(String key, {double height = 64, bool scientific = false}) {
    final scheme = Theme.of(context).colorScheme;
    final isOperator = '÷×-+='.contains(key);
    final Color bg;
    final Color fg;
    if (isOperator) {
      bg = scheme.primary;
      fg = scheme.onPrimary;
    } else if (scientific) {
      bg = scheme.secondaryContainer;
      fg = scheme.onSecondaryContainer;
    } else {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.onSurface;
    }
    return Padding(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        height: height,
        child: FilledButton(
          onPressed: () => _onKey(key),
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Text(
            key.length > 1 ? key.replaceAll('(', '') : key, // "sin(" -> "sin", but keep "("
            style: TextStyle(fontSize: scientific ? 20 : 26),
          ),
        ),
      ),
    );
  }

  Widget _buildResult() {
    final scheme = Theme.of(context).colorScheme;
    if (_fraction != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_fraction!, style: TextStyle(fontSize: 32, color: scheme.primary)),
          Text('≈ $_result',
              style: TextStyle(fontSize: 22, color: scheme.onSurfaceVariant)),
        ],
      );
    }
    return Text(_result, style: TextStyle(fontSize: 28, color: scheme.primary));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ActionChip(
                    label: Text(_degrees ? 'DEG' : 'RAD'),
                    onPressed: () => setState(() {
                      _degrees = !_degrees;
                      if (_result.isNotEmpty) _calculate();
                    }),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    label: Text(_engineering ? 'ENG' : 'NORM'),
                    onPressed: () => setState(() {
                      _engineering = !_engineering;
                      if (_result.isNotEmpty) _calculate();
                    }),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _expression,
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 36),
                    ),
                    const SizedBox(height: 8),
                    _buildResult(),
                  ],
                ),
              ),
            ),
            for (final row in _sciKeys)
              Row(children: [
                for (final key in row)
                  Expanded(child: _buildKey(key, height: 48, scientific: true)),
              ]),
            for (final row in _keys)
              Row(children: [
                for (final key in row) Expanded(child: _buildKey(key)),
              ]),
          ],
        ),
      ),
    );
  }
}