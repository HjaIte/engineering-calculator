import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'haptics.dart';

class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

const accentOptions = [
  AccentOption('Orange', Color(0xFFFF9800)),
  AccentOption('Amber', Color(0xFFFFC107)),
  AccentOption('Red', Color(0xFFEF5350)),
  AccentOption('Pink', Color(0xFFEC407A)),
  AccentOption('Purple', Color(0xFFAB47BC)),
  AccentOption('Blue', Color(0xFF42A5F5)),
  AccentOption('Teal', Color(0xFF26A69A)),
  AccentOption('Green', Color(0xFF66BB6A)),
];

/// Theme choices, saved between launches.
class AppSettings extends ChangeNotifier {
  ThemeMode mode = ThemeMode.dark;
  int accent = 0;
  bool haptics = true;

  Color get accentColor => accentOptions[accent].color;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    mode = ThemeMode
        .values[(p.getInt('themeMode') ?? ThemeMode.dark.index).clamp(0, 2).toInt()];
    accent =
        (p.getInt('accent') ?? 0).clamp(0, accentOptions.length - 1).toInt();
    haptics = p.getBool('haptics') ?? true;
    Haptics.enabled = haptics;
  }

  Future<void> setMode(ThemeMode m) async {
    mode = m;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt('themeMode', m.index);
  }

  Future<void> setAccent(int i) async {
    accent = i;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setInt('accent', i);
  }

  Future<void> setHaptics(bool v) async {
    haptics = v;
    Haptics.enabled = v;
    notifyListeners();
    if (v) Haptics.confirm(); // a short buzz so you feel it switch on
    final p = await SharedPreferences.getInstance();
    await p.setBool('haptics', v);
  }
}

final appSettings = AppSettings();

/// Colours that depend on light/dark and the accent. Set once per theme
/// change by the app root (see CalculatorApp), read anywhere.
class Pal {
  static bool dark = true;
  static Color accent = const Color(0xFFFF9800);

  static Color get text =>
      dark ? Colors.white : const Color(0xFF111114);
  static Color get panel =>
      dark ? const Color(0xFF1A1A1F) : const Color(0xFFD6D6E0);
  static Color get card =>
      dark ? const Color(0xFF16161A) : const Color(0xFFFFFFFF);
  static Color get cell =>
      dark ? const Color(0xFF1F1F25) : const Color(0xFFCFCFDA);
  static Color get keyAlt =>
      dark ? const Color(0xFF25252A) : const Color(0xFFBDBDCB);
  static Color get input =>
      dark ? const Color(0xFF1A1A1F) : const Color(0xFFFFFFFF);
  static Color get outline =>
      dark ? const Color(0xFF3A3A44) : const Color(0xFF7A7A8A);

  static Color get sciFg => HSLColor.fromColor(accent)
      .withLightness(dark ? 0.72 : 0.30)
      .toColor();

  static Color get arcBg => Color.alphaBlend(
        accent.withValues(alpha: dark ? 0.14 : 0.22),
        dark ? const Color(0xFF0B0B0D) : Colors.white,
      );
  static Color get arcBorder => accent.withValues(alpha: dark ? 0.55 : 0.85);
}

Color _forLight(Color c) {
  final h = HSLColor.fromColor(c);
  return h.withLightness(h.lightness.clamp(0.0, 0.42).toDouble()).toColor();
}

ThemeData buildTheme(Brightness b, Color accent) {
  final dark = b == Brightness.dark;
  final primary = dark ? accent : _forLight(accent);
  final onPrimary =
      ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
          ? Colors.white
          : Colors.black;
  final bg = dark ? const Color(0xFF0B0B0D) : const Color(0xFFE4E4EB);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    surface: bg,
    onSurface: dark ? Colors.white : const Color(0xFF111114),
    surfaceContainerHighest:
        dark ? const Color(0xFF25252A) : const Color(0xFFFFFFFF),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
  );
}

void showAppearanceSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListenableBuilder(
        listenable: appSettings,
        builder: (ctx, _) {
          final scheme = Theme.of(ctx).colorScheme;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Appearance', style: TextStyle(fontSize: 20)),
                const SizedBox(height: 16),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {appSettings.mode},
                  onSelectionChanged: (s) => appSettings.setMode(s.first),
                ),
                const SizedBox(height: 22),
                const Text('Accent colour', style: TextStyle(fontSize: 15)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (var i = 0; i < accentOptions.length; i++)
                      Tooltip(
                        message: accentOptions[i].name,
                        child: GestureDetector(
                          onTap: () => appSettings.setAccent(i),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: accentOptions[i].color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: appSettings.accent == i
                                    ? scheme.onSurface
                                    : Colors.transparent,
                                width: 3,
                              ),
                            ),
                            child: appSettings.accent == i
                                ? Icon(
                                    Icons.check,
                                    color: ThemeData.estimateBrightnessForColor(
                                                accentOptions[i].color) ==
                                            Brightness.dark
                                        ? Colors.white
                                        : Colors.black,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Haptic feedback'),
                  value: appSettings.haptics,
                  onChanged: appSettings.setHaptics,
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}