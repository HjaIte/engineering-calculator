import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'calculator.dart';
import 'components_screen.dart';
import 'converter_screen.dart';
import 'graph_screen.dart';
import 'matrix_screen.dart'; // Part E
import 'programmer_screen.dart';
import 'response_screen.dart';
import 'stats_screen.dart';
import 'package:flutter/services.dart';
import 'app_theme.dart';
import 'efield_screen.dart';
import 'haptics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appSettings.load(); // so the first frame already has the right theme
  runApp(const CalculatorApp());
}

class _HistoryEntry {
  const _HistoryEntry(this.expression, this.result);
  final String expression;
  final String result;
}

enum _CMode { real, rect, polar }

enum _NumFmt { norm, eng, si }

class CalculatorApp extends StatelessWidget {
  const CalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) => MaterialApp(
        title: 'EngCalc',
        debugShowCheckedModeBanner: false,
        themeMode: appSettings.mode,
        theme: buildTheme(Brightness.light, appSettings.accentColor),
        darkTheme: buildTheme(Brightness.dark, appSettings.accentColor),
        builder: (context, child) {
          final scheme = Theme.of(context).colorScheme;
          Pal.dark = scheme.brightness == Brightness.dark;
          Pal.accent = scheme.primary;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: Pal.dark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: child!,
          );
        },
        home: const CalculatorScreen(),
      ),
    );
  }
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final _exprCtl = TextEditingController();
  final _exprFocus = FocusNode();
  String _result = '';
  String? _fraction;
  double? _ans;
  Complex? _ansC;
  bool _degrees = false;
  _NumFmt _numFmt = _NumFmt.norm;
  _CMode _cmode = _CMode.real;
  bool _sciOpen = false;

  /// Whether the last call to _calculate produced a result (for haptics).
  bool _lastOk = true;

  final Map<String, double> _stored = {};
  final List<_HistoryEntry> _history = [];
  static const _varNames = ['A', 'B', 'C', 'D', 'E', 'F'];

  Map<String, double> get _allVars => {..._stored, 'Ans': _ans ?? 0};

  /// The expression text. Setting it puts the cursor at the end.
  String get _expression => _exprCtl.text;
  set _expression(String v) {
    _exprCtl.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
  }

  static const _sciKeys = [
    ['asin(', 'acos(', 'atan(', '×10^'],
    ['sin(', 'cos(', 'tan(', '^'],
    ['ln(', '√(', 'π', 'log('],
    ['x', '!', 'e', 'EQ'],
    ['Ans', '±', 'VAR', 'HIST'],
    ['diff(', 'integ(', 'sum(', 'prod('],
    ['CONST', ','],
    ['∥', 'm', 'k', 'M'],
    ['p', 'n', 'µ', 'G'],
  ];

  static const _cplxKeys = [
    ['i', 'abs(', 'arg(', 'conj('],
    ['re(', 'im(', 'exp(', '∠'],
  ];

  List<List<String>> get _sciRows =>
      _cmode == _CMode.real ? _sciKeys : [..._sciKeys, ..._cplxKeys];

  static const _keys = [
    ['C', '(', ')', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['0', '.', '⌫', '='],
  ];

  static const _arcKeys = {'asin(', 'acos(', 'atan('};

  /// Deleted as a whole by ⌫ (longest first).
  static const _tokens = [
    'asin(', 'acos(', 'atan(', 'conj(', 'integ(', 'diff(', 'prod(', 'sqrt(',
    'sin(', 'cos(', 'tan(', 'sum(', 'log(', 'abs(', 'exp(', 'arg(',
    'ln(', 're(', 'im(', '√(', 'Ans',
  ];

  static const _constants = [
    ('Speed of light', 'c', '299792458', 'm/s'),
    ('Planck constant', 'h', '6.62607015×10^-34', 'J·s'),
    ('Reduced Planck', 'ħ', '1.054571817×10^-34', 'J·s'),
    ('Elementary charge', 'q', '1.602176634×10^-19', 'C'),
    ('Boltzmann constant', 'k', '1.380649×10^-23', 'J/K'),
    ('Thermal voltage kT/q at 300 K', 'Vt', '0.025852', 'V'),
    ('Avogadro constant', 'N_A', '6.02214076×10^23', '1/mol'),
    ('Gas constant', 'R', '8.314462618', 'J/(mol·K)'),
    ('Vacuum permittivity', 'ε₀', '8.8541878128×10^-12', 'F/m'),
    ('Vacuum permeability', 'μ₀', '1.25663706212×10^-6', 'H/m'),
    ('Impedance of free space', 'Z₀', '376.730313668', 'Ω'),
    ('Standard gravity', 'g', '9.80665', 'm/s²'),
    ('Gravitational constant', 'G', '6.6743×10^-11', 'm³/(kg·s²)'),
    ('Electron mass', 'mₑ', '9.1093837015×10^-31', 'kg'),
    ('Proton mass', 'mₚ', '1.67262192369×10^-27', 'kg'),
    ('Stefan–Boltzmann', 'σ', '5.670374419×10^-8', 'W/(m²·K⁴)'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _exprCtl.dispose();
    _exprFocus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ persistence

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _degrees = p.getBool('degrees') ?? false;
      _numFmt = _NumFmt.values[(p.getInt('numFmt') ?? 0).clamp(0, 2).toInt()];
      _cmode = _CMode.values[(p.getInt('cmode') ?? 0).clamp(0, 2).toInt()];
      _sciOpen = p.getBool('sciOpen') ?? false;
      _ans = p.getDouble('ans');
      _ansC = _ans == null ? null : Complex(_ans!);
      try {
        final vars =
            jsonDecode(p.getString('vars') ?? '{}') as Map<String, dynamic>;
        _stored.clear();
        vars.forEach((k, v) => _stored[k] = (v as num).toDouble());
        final hist =
            jsonDecode(p.getString('history') ?? '[]') as List<dynamic>;
        _history.clear();
        for (final h in hist) {
          final m = h as Map<String, dynamic>;
          _history.add(_HistoryEntry(m['e'] as String, m['r'] as String));
        }
      } catch (_) {
        // Corrupt data: start fresh.
      }
    });
  }

  Future<void> _save() async {
    final degrees = _degrees, numFmt = _numFmt.index, cmode = _cmode.index;
    final sciOpen = _sciOpen, ans = _ans;
    final vars = jsonEncode(_stored);
    final hist = jsonEncode([
      for (final h in _history) {'e': h.expression, 'r': h.result},
    ]);
    final p = await SharedPreferences.getInstance();
    await p.setBool('degrees', degrees);
    await p.setInt('numFmt', numFmt);
    await p.setInt('cmode', cmode);
    await p.setBool('sciOpen', sciOpen);
    await p.setString('vars', vars);
    await p.setString('history', hist);
    if (ans == null) {
      await p.remove('ans');
    } else {
      await p.setDouble('ans', ans);
    }
  }

  // --------------------------------------------------------------- editing

  void _insert(String t) {
    final v = _exprCtl.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    _exprCtl.value = TextEditingValue(
      text: v.text.replaceRange(start, end, t),
      selection: TextSelection.collapsed(offset: start + t.length),
    );
    _result = '';
    _fraction = null;
  }

  void _backspace() {
    final v = _exprCtl.value;
    final sel = v.selection;
    var start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    if (start == end) {
      if (start == 0) return;
      final before = v.text.substring(0, start);
      var cut = 1;
      for (final t in _tokens) {
        if (before.endsWith(t)) {
          cut = t.length;
          break;
        }
      }
      start -= cut;
    }
    _exprCtl.value = TextEditingValue(
      text: v.text.replaceRange(start, end, ''),
      selection: TextSelection.collapsed(offset: start),
    );
    _result = '';
    _fraction = null;
  }

  void _moveCursor(int d) {
    final len = _exprCtl.text.length;
    final sel = _exprCtl.selection;
    final cur = sel.isValid ? sel.extentOffset : len;
    _exprCtl.selection =
        TextSelection.collapsed(offset: (cur + d).clamp(0, len).toInt());
  }

  // ------------------------------------------------------------ formatting

  String _fmt(double v) => switch (_numFmt) {
        _NumFmt.norm => Calculator.format(v),
        _NumFmt.eng => Calculator.formatEngineering(v),
        _NumFmt.si => Calculator.formatSI(v),
      };

  String _fmtC(Complex z) => Calculator.formatComplex(z,
      engineering: _numFmt == _NumFmt.eng,
      si: _numFmt == _NumFmt.si,
      polar: _cmode == _CMode.polar,
      degrees: _degrees);

  String _formatRoots(List<double> roots) {
    const maxShown = 6;
    final shown = roots.take(maxShown).map((r) => 'x = ${_fmt(r)}').join('\n');
    return roots.length > maxShown
        ? '$shown\n+${roots.length - maxShown} more'
        : shown;
  }

  String _formatComplexRoots(List<Complex> roots) {
    const maxShown = 6;
    final shown =
        roots.take(maxShown).map((r) => 'x = ${_fmtC(r)}').join('\n');
    return roots.length > maxShown
        ? '$shown\n+${roots.length - maxShown} more'
        : shown;
  }

  void _addHistory() {
    final shown = _fraction != null
        ? '$_fraction ≈ $_result'
        : _result.replaceAll('\n', ', ');
    _history.insert(0, _HistoryEntry(_expression, shown));
    if (_history.length > 100) _history.removeLast();
  }

  // ------------------------------------------------------------ calculation

  void _calculate({bool record = true}) {
    if (_expression.isEmpty) return;
    _fraction = null;
    try {
      final complex = _cmode != _CMode.real;
      if (_expression.contains('=')) {
        if (complex) {
          final roots = Calculator.solveComplex(_expression,
              degrees: _degrees, vars: _allVars);
          _result = roots.isEmpty
              ? 'No roots found near the origin'
              : _formatComplexRoots(roots);
        } else {
          final roots =
              Calculator.solve(_expression, degrees: _degrees, vars: _allVars);
          _result = roots.isEmpty
              ? 'No real solution from -100 to 100\n(try ℂ mode for complex roots)'
              : _formatRoots(roots);
        }
      } else if (complex) {
        final z = Calculator.evaluateComplex(_expression,
            degrees: _degrees,
            vars: _allVars,
            complexVars: {'Ans': ?_ansC});
        _ansC = z;
        if (z.im == 0) _ans = z.re;
        _result = _fmtC(z);
      } else {
        final v = Calculator.evaluate(_expression,
            degrees: _degrees, vars: _allVars);
        _ans = v;
        _ansC = Complex(v);
        final exact = Calculator.evaluateExact(_expression);
        _fraction =
            (exact != null && !exact.isInteger && _expression.contains('÷'))
                ? exact.toString()
                : null;
        _result = _fmt(v);
      }
      _lastOk = true;
      if (record) _addHistory();
    } on FormatException catch (e) {
      _result = e.message;
      _fraction = null;
      _lastOk = false;
    }
    _save();
  }

  /// True for "-( ... )" where the first "(" closes at the very end.
  bool _isWholeNegated() {
    final s = _expression;
    if (!s.startsWith('-(')) return false;
    var depth = 0;
    for (var i = 1; i < s.length; i++) {
      if (s[i] == '(') depth++;
      if (s[i] == ')') {
        depth--;
        if (depth == 0) return i == s.length - 1;
      }
    }
    return false;
  }

  void _negate() {
    if (_expression.isEmpty) return;
    _expression = _isWholeNegated()
        ? _expression.substring(2, _expression.length - 1)
        : '-($_expression)';
    _result = '';
    _fraction = null;
  }

  // ---------------------------------------------------------------- screens

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _openGraph() {
    Haptics.key();
    _push(GraphScreen(
      initialExpression: _cmode == _CMode.real &&
              _expression.contains('x') &&
              !_expression.contains('=')
          ? _expression
          : '',
      degrees: _degrees,
      vars: _allVars,
      startInPlane: _cmode != _CMode.real,
    ));
  }

  void _openTool(String v) {
    Haptics.key();
    switch (v) {
      case 'response':
        _push(ResponseScreen(vars: _allVars));
      case 'matrix': // Part E
        _push(MatrixScreen(vars: _allVars)); // Part E
      case 'stats':
        _push(StatsScreen(vars: _allVars));
      case 'prog':
        _push(const ProgrammerScreen());
      case 'units':
        _push(const ConverterScreen());
      case 'parts':
        _push(const ComponentsScreen());
      case 'theme':
        showAppearanceSheet(context);
      case 'efield':
        _push(const EFieldScreen());
    }
  }

  void _showConstants() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text('Constants', style: TextStyle(fontSize: 20)),
                subtitle: Text('Tap to insert at the cursor'),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _constants.length,
                  itemBuilder: (_, i) {
                    final (name, sym, expr, unit) = _constants[i];
                    return ListTile(
                      dense: true,
                      title: Text('$sym   $name'),
                      subtitle: Text('$expr $unit'),
                      onTap: () {
                        Haptics.key();
                        Navigator.pop(ctx);
                        setState(
                            () => _insert(expr.contains('×') ? '($expr)' : expr));
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showVariables() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text('Variables', style: TextStyle(fontSize: 20)),
                subtitle: Text('Tap to insert · long-press to clear'),
              ),
              for (final name in _varNames)
                ListTile(
                  title: Text(
                    '$name = ${_stored.containsKey(name) ? _fmt(_stored[name]!) : '—'}',
                  ),
                  onTap: () {
                    Haptics.key();
                    Navigator.pop(ctx);
                    setState(() => _insert(name));
                  },
                  onLongPress: () {
                    Haptics.op();
                    setState(() {
                      _stored.remove(name);
                    });
                    _save();
                    setSheet(() {});
                  },
                  trailing: TextButton(
                    onPressed: _ans == null
                        ? null
                        : () {
                            Haptics.confirm();
                            setState(() {
                              _stored[name] = _ans!;
                            });
                            _save();
                            setSheet(() {});
                          },
                    child: const Text('Store Ans'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showHistory() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: const Text('History', style: TextStyle(fontSize: 20)),
                  trailing: TextButton(
                    onPressed: _history.isEmpty
                        ? null
                        : () {
                            Haptics.op();
                            setState(_history.clear);
                            _save();
                            setSheet(() {});
                          },
                    child: const Text('Clear'),
                  ),
                ),
                if (_history.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No calculations yet'),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _history.length,
                      itemBuilder: (_, i) {
                        final h = _history[i];
                        return ListTile(
                          title: Text(h.expression),
                          subtitle: Text(h.result),
                          onTap: () {
                            Haptics.key();
                            Navigator.pop(ctx);
                            setState(() {
                              _expression = h.expression;
                              _result = '';
                              _fraction = null;
                            });
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- keys

  /// Light tick for digits and brackets, a firmer tap for everything else.
  void _keyHaptic(String key) {
    if (key.length == 1 && '0123456789.()'.contains(key)) {
      Haptics.key();
    } else {
      Haptics.op();
    }
  }

  void _onKey(String key) {
    if (key == 'VAR') {
      Haptics.key();
      _showVariables();
      return;
    }
    if (key == 'HIST') {
      Haptics.key();
      _showHistory();
      return;
    }
    if (key == 'CONST') {
      Haptics.key();
      _showConstants();
      return;
    }
    if (key != '=') _keyHaptic(key);
    setState(() {
      switch (key) {
        case 'C':
          _expression = '';
          _result = '';
          _fraction = null;
        case '⌫':
          _backspace();
        case '=':
          if (_expression.isEmpty) {
            Haptics.key();
          } else {
            _calculate();
            if (_lastOk) {
              Haptics.confirm();
            } else {
              Haptics.error();
            }
          }
        case 'EQ':
          _insert('=');
        case '±':
          _negate();
        default:
          _insert(key);
      }
    });
  }

  String _label(String key) {
    switch (key) {
      case 'asin(':
        return 'sin⁻¹';
      case 'acos(':
        return 'cos⁻¹';
      case 'atan(':
        return 'tan⁻¹';
      case '×10^':
        return '×10ˣ';
      case 'diff(':
        return 'd/dx';
      case 'integ(':
        return '∫';
      case 'sum(':
        return 'Σ';
      case 'prod(':
        return 'Π';
      case 'CONST':
        return 'const';
      case 're(':
        return 'Re';
      case 'im(':
        return 'Im';
      case 'EQ':
        return '=';
      case '=':
        return 'Enter';
    }
    return key.length > 1 ? key.replaceAll('(', '') : key;
  }

  Widget _buildKey(String key, {double height = 64, bool scientific = false}) {
    final scheme = Theme.of(context).colorScheme;
    final isOperator = '÷×-+='.contains(key) && key.length == 1;
    final isArc = _arcKeys.contains(key);

    Color bg;
    Color fg;
    BorderSide side = BorderSide.none;

    if (isOperator) {
      bg = scheme.primary;
      fg = scheme.onPrimary;
    } else if (isArc) {
      bg = Pal.arcBg; // dark amber
      fg = Pal.sciFg;
      side = BorderSide(color: Pal.arcBorder, width: 1);
    } else if (scientific) {
      bg = Pal.panel;
      fg = Pal.sciFg;
    } else if (key == 'C') {
      bg = Pal.keyAlt;
      fg = scheme.primary;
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
            side: side,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Text(
            _label(key),
            style: TextStyle(
              fontSize: key == '=' ? 20 : (scientific ? 20 : 26),
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ parts

  Widget _buildResult() {
    final scheme = Theme.of(context).colorScheme;
    if (_fraction != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_fraction!,
              style: TextStyle(fontSize: 32, color: scheme.primary)),
          Text('≈ $_result',
              style: TextStyle(fontSize: 22, color: scheme.onSurfaceVariant)),
        ],
      );
    }
    return Text(
      _result,
      textAlign: TextAlign.end,
      style: TextStyle(fontSize: 28, color: scheme.primary),
    );
  }

  Widget _display() {
    return Align(
      alignment: Alignment.bottomRight,
      child: SingleChildScrollView(
        reverse: true,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            TextField(
              controller: _exprCtl,
              focusNode: _exprFocus,
              autofocus: true,
              keyboardType: TextInputType.none, // our own keypad
              showCursor: true,
              maxLines: null,
              textAlign: TextAlign.end,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 36),
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() {
                _result = '';
                _fraction = null;
              }),
            ),
            const SizedBox(height: 8),
            _buildResult(),
          ],
        ),
      ),
    );
  }

  Widget _topBar(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Graph',
            icon: const Icon(Icons.show_chart),
            color: scheme.primary,
            onPressed: _openGraph,
          ),
          PopupMenuButton<String>(
            tooltip: 'Tools',
            icon: Icon(Icons.apps, color: scheme.primary),
            onSelected: _openTool,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'response', child: Text('Frequency response')),
              PopupMenuItem(value: 'matrix', child: Text('Matrices')), // Part E
              PopupMenuItem(value: 'stats', child: Text('Statistics')),
              PopupMenuItem(value: 'prog', child: Text('Programmer (hex / bin)')),
              PopupMenuItem(value: 'units', child: Text('Unit converter')),
              PopupMenuItem(value: 'parts', child: Text('Resistors & circuits')),
              PopupMenuItem(value: 'efield', child: Text('Electric field')),
              PopupMenuItem(value: 'theme', child: Text('Appearance')),
            ],
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ActionChip(
                      label: Text(_degrees ? 'DEG' : 'RAD'),
                      onPressed: () {
                        Haptics.key();
                        setState(() {
                          _degrees = !_degrees;
                          if (_result.isNotEmpty) _calculate(record: false);
                        });
                        _save();
                      },
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      label: Text(switch (_numFmt) {
                        _NumFmt.norm => 'NORM',
                        _NumFmt.eng => 'ENG',
                        _NumFmt.si => 'SI',
                      }),
                      onPressed: () {
                        Haptics.key();
                        setState(() {
                          _numFmt =
                              _NumFmt.values[(_numFmt.index + 1) % 3];
                          if (_result.isNotEmpty) _calculate(record: false);
                        });
                        _save();
                      },
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      label: Text(switch (_cmode) {
                        _CMode.real => 'ℝ',
                        _CMode.rect => 'a+bi',
                        _CMode.polar => 'r∠θ',
                      }),
                      onPressed: () {
                        Haptics.key();
                        setState(() {
                          _cmode = _CMode.values[(_cmode.index + 1) % 3];
                          if (_result.isNotEmpty) _calculate(record: false);
                        });
                        _save();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _arrow(IconData icon, String tip, int d) {
    return IconButton(
      tooltip: tip,
      icon: Icon(icon),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 48, height: 36),
      onPressed: () {
        Haptics.key();
        _moveCursor(d);
      },
    );
  }

  /// Portrait: cursor arrows on both sides of the "Scientific" handle.
  Widget _sciToggle(ColorScheme scheme) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          _arrow(Icons.chevron_left, 'Cursor left', -1),
          Expanded(
            child: InkWell(
              onTap: () {
                Haptics.key();
                setState(() => _sciOpen = !_sciOpen);
                _save();
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _sciOpen
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_up,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text('Scientific',
                      style: TextStyle(color: scheme.primary, fontSize: 13)),
                ],
              ),
            ),
          ),
          _arrow(Icons.chevron_right, 'Cursor right', 1),
        ],
      ),
    );
  }

  Widget _cursorRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _arrow(Icons.chevron_left, 'Cursor left', -1),
        _arrow(Icons.chevron_right, 'Cursor right', 1),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _sciGrid(double keyHeight) {
    return Column(
      children: [
        for (final row in _sciRows)
          Row(children: [
            for (final key in row)
              Expanded(
                child: _buildKey(key, height: keyHeight, scientific: true),
              ),
          ]),
      ],
    );
  }

  Widget _portrait(ColorScheme scheme) {
    final keyHeight = _sciOpen ? 50.0 : 70.0;
    return SafeArea(
      child: Column(
        children: [
          _topBar(scheme),
          Expanded(child: _display()),
          _sciToggle(scheme),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _sciOpen
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: SingleChildScrollView(child: _sciGrid(38)),
                  )
                : const SizedBox(width: double.infinity),
          ),
          for (final row in _keys)
            Row(children: [
              for (final key in row)
                Expanded(child: _buildKey(key, height: keyHeight)),
            ]),
        ],
      ),
    );
  }

  Widget _landscape(ColorScheme scheme) {
    return SafeArea(
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              children: [
                _topBar(scheme),
                Expanded(child: _display()),
                _cursorRow(),
              ],
            ),
          ),
          Expanded(
            flex: 7,
            child: LayoutBuilder(
              builder: (context, box) {
                final sci = ((box.maxHeight / _sciRows.length) - 8)
                    .clamp(30.0, 44.0)
                    .toDouble();
                final basic = ((box.maxHeight / _keys.length) - 8)
                    .clamp(36.0, 64.0)
                    .toDouble();
                return Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(child: _sciGrid(sci)),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final row in _keys)
                            Row(children: [
                              for (final key in row)
                                Expanded(
                                  child: _buildKey(key, height: basic),
                                ),
                            ]),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    return Scaffold(
      body: landscape ? _landscape(scheme) : _portrait(scheme),
    );
  }
}