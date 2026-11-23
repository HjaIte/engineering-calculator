import 'package:flutter/services.dart';

/// One place for all vibration feedback, so it can be switched off in
/// Appearance and tuned in a single file.
class Haptics {
  static bool enabled = true;

  /// Digits, brackets and other ordinary keys.
  static void key() {
    if (enabled) HapticFeedback.selectionClick();
  }

  /// Operators and function keys.
  static void op() {
    if (enabled) HapticFeedback.lightImpact();
  }

  /// "=" / Enter, and successful actions.
  static void confirm() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  /// Math errors and rejected input: two strong pulses, clearly unlike Enter.
  static Future<void> error() async {
    if (!enabled) return;
    HapticFeedback.vibrate();
    await Future<void>.delayed(const Duration(milliseconds: 140));
    if (enabled) HapticFeedback.vibrate();
  }
}