# EngCalc

An engineering calculator for Android, built with Flutter. It combines a scientific calculator with graphing, complex numbers, circuit tools and visualisers, and works fully offline.

## Features

**Calculator**
- Arithmetic, powers, roots, `ln`, `log`, trig and inverse trig (DEG/RAD), factorial
- Exact fractions for rational arithmetic (`1÷3` shows `1/3 ≈ 0.333333333333`)
- NORM, ENG (exponent multiple of 3) and SI-prefix (`4.7k`, `3.3m`) output
- Large and small exponents (`5.972×10^24`), a `×10ˣ` key
- Equation solver (`x^2=4`), stored variables A–F, `Ans`, history
- Calculus in expressions: `diff`, `integ`, `sum`, `prod`
- Parallel operator `∥` for resistors
- Complex mode (`a+bi` and polar `r∠θ`), including complex equation solving
- Physical constants sheet
- Expression cursor editing, landscape layout, state saved between launches

**Graphing**
- Up to 4 functions at once, with roots, extrema, y-intercepts and intersections
- Tap-to-trace with tangent line, definite integral shading, table of values
- Pan and pinch-zoom, custom graph keypad
- Complex plane view: domain colouring of f(z) with zeros, poles and unit circle
- 3D surface plots, `z = f(x, y)` (rotate and zoom)

**Tools** (apps icon, top left)
- Frequency response (Bode plots, −3 dB point, phase margin)
- Matrices: add, multiply, determinant, inverse, rank, rref, eigenvalues, solve `A·X = B`
- Gaussian elimination with step-by-step row operations, and "From equations" input (`2x + y = 5`)
- Statistics, programmer calculator (hex / bin / bitwise), unit converter
- Resistors and circuits: E-series, resistor colour code, divider, RC/RL/LC, op-amp gain and more
- Electric field visualiser: point charges, field lines, equipotentials, potential map
- Appearance: light/dark/system theme, accent colour, haptic feedback toggle

## Getting started

Requirements: Flutter (stable), Android SDK, and an emulator or a phone.

```sh
git clone git@github.com:HjaIte/engineering-calculator.git
cd engineering-calculator
flutter pub get
flutter run
```

Check the code:

```sh
flutter analyze
flutter test
```

## App icon

The icon sources are in `assets/icon/`. After changing them, regenerate the Android icons:

```sh
dart run flutter_launcher_icons
```

## Building an APK

```sh
flutter build apk --release --split-per-abi
```

Most phones need `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

Install over USB (USB debugging enabled in Developer options, `android-tools` installed):

```sh
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Or copy the APK to the phone and open it in the Files app.

Raise the number after `+` in `pubspec.yaml` (`version: 1.0.0+N`) for every build you install over an old one.

Release builds are signed with Flutter's debug key. An APK built on another machine (including CI) has a different key, so uninstall the app before switching between them. This also clears saved variables and history.

## Continuous integration

Every push to `main` runs `flutter analyze`, `flutter test` and builds a release APK. If analyze or tests fail, nothing is built. Download the APK from the **Actions** tab, in the run's artifacts.

## Project structure

```
lib/
  main.dart               calculator screen, tools menu
  calculator.dart         evaluation, solving, number formatting
  src/                    parser, rational, complex, plot, response
  graph_screen.dart       2D graphing and complex plane
  surface.dart / surface_screen.dart      3D surface plots
  matrix.dart / matrix_screen.dart        matrices and Gauss steps
  elimination.dart        Gaussian elimination and equation parsing
  response_screen.dart    frequency response
  stats*.dart, bitcalc.dart, programmer_screen.dart
  units.dart, converter_screen.dart
  components.dart, components_screen.dart  E-series, colour code, circuits
  efield.dart, efield_screen.dart         electric field visualiser
  haptics.dart            vibration feedback
  app_theme.dart          theme, accent colours, settings
test/                     unit tests for the engine and tools
assets/icon/              app icon sources
```

## Workflow

One git branch per feature, merged into `main` once `flutter analyze` and `flutter test` pass.

## Known limits

- Numbers are 64-bit doubles (about 15–16 significant digits, range up to about 1.8×10³⁰⁸). Exact fractions are available for rational arithmetic only.
- Gauss step output needs real numbers (no complex cells).
- The package id is still `com.example.engineering_calculator` and must be changed before any Play Store release.

## AI disclosure

Most of the code in this project was written with the help of an AI assistant (Anthropic's Claude and Google's Gemini), working from my feature requests. I directed the design, tested the app on an emulator and a real phone, and fixed the problems I found, but the code was not hand-written line by line, and not every line has been independently reviewed.

## Accuracy disclaimer

EngCalc is a hobby project and comes with no warranty. Results come from 64-bit floating-point arithmetic and numerical methods (root finding, integration, eigenvalues and so on) that can be inaccurate in edge cases. Do not rely on it for safety-critical, medical, structural or financial work without checking the results independently. Bug reports are welcome as issues.

## License

MIT, see [LICENSE](LICENSE).