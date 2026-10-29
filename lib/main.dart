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

  static const _keys = [
    ['C', '(', ')', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['0', '.', '⌫', '='],
  ];

  void _onKey(String key) {
    setState(() {
      switch (key) {
        case 'C':
          _expression = '';
          _result = '';
        case '⌫':
          if (_expression.isNotEmpty) {
            _expression = _expression.substring(0, _expression.length - 1);
          }
          _result = '';
        case '=':
          if (_expression.isEmpty) return;
          try {
            _result = Calculator.format(Calculator.evaluate(_expression));
          } on FormatException catch (e) {
            _result = e.message;
          }
        default:
          _expression += key;
          _result = '';
      }
    });
  }

  Widget _buildKey(String key) {
    final scheme = Theme.of(context).colorScheme;
    final isOperator = '÷×-+='.contains(key);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        height: 72,
        child: FilledButton(
          onPressed: () => _onKey(key),
          style: FilledButton.styleFrom(
            backgroundColor:
                isOperator ? scheme.primary : scheme.surfaceContainerHighest,
            foregroundColor: isOperator ? scheme.onPrimary : scheme.onSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Text(key, style: const TextStyle(fontSize: 26)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_expression, style: const TextStyle(fontSize: 36)),
                    const SizedBox(height: 8),
                    Text(
                      _result,
                      style: TextStyle(
                        fontSize: 28,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final row in _keys)
              Row(children: [for (final key in row) Expanded(child: _buildKey(key))]),
          ],
        ),
      ),
    );
  }
}