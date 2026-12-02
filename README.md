<div align="center">

<img src="assets/icon/icon.png" width="110" alt="EngCalc icon">

# EngCalc

**An engineering calculator for Android, built with Flutter.**

Scientific and complex math, graphing, matrices, circuit tools and an electric field visualiser. Fully offline.

[![Build](https://github.com/HjaIte/engineering-calculator/actions/workflows/build.yml/badge.svg)](https://github.com/HjaIte/engineering-calculator/actions/workflows/build.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter)
![Platform](https://img.shields.io/badge/platform-Android-3DDC84?logo=android&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

</div>

<p align="center">
  <img src="docs/screenshots/calculator.png" width="23%" alt="Calculator">
  <img src="docs/screenshots/graph.png" width="23%" alt="Graphing">
  <img src="docs/screenshots/complex.png" width="23%" alt="Complex plane">
  <img src="docs/screenshots/efield.png" width="23%" alt="Electric field">
</p>

## Features

### Calculator
- Arithmetic, powers, roots, `ln`, `log`, trig and inverse trig (DEG/RAD), factorial
- Exact fractions for rational arithmetic (`1÷3` shows `1/3 ≈ 0.333333333333`)
- NORM, ENG (exponent multiple of 3) and SI-prefix (`4.7k`, `3.3m`) output
- Very large and small values (`5.972×10^24`) and a `×10ˣ` key
- Equation solver (`x^2=4`), stored variables A–F, `Ans`, history
- Calculus in expressions: `diff`, `integ`, `sum`, `prod`
- Parallel operator `∥` for resistors
- Complex mode (`a+bi` and polar `r∠θ`), including complex equation solving
- Physical constants sheet, cursor editing, landscape layout
- State is saved between launches

### Graphing
- Up to 4 functions at once, with roots, extrema, y-intercepts and intersections
- Tap-to-trace with tangent line, definite integral shading, table of values
- Pan and pinch-zoom, dedicated graph keypad
- Complex plane view: domain colouring of f(z) with zeros, poles and unit circle

### Tools
Open them from the apps icon at the top left.

| Tool | What it does |
|---|---|
| Frequency response | Bode plots, −3 dB point, phase margin |
| Matrices | Add, multiply, determinant, inverse, rank, rref, eigenvalues, solve `A·X = B` |
| Gaussian elimination | Step-by-step row operations, "From equations" input (`2x + y = 5`) |
| Statistics | Descriptive statistics for data sets |
| Programmer | Hex / binary / bitwise operations |
| Unit converter | Common engineering units |
| Resistors & circuits | E-series, colour code, divider, RC/RL/LC, op-amp gain and more |
| Electric field | Point charges, field lines, equipotentials, potential map |
| Appearance | Light/dark/system theme, accent colour, haptic feedback |

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/scientific.png" width="220"><br><sub>Scientific panel, ENG format</sub></td>
    <td align="center"><img src="docs/screenshots/matrices1.png" width="220"><br><sub>Matrices and Gauss result</sub></td>
    <td align="center"><img src="docs/screenshots/matrices2.png" width="220"><br><sub>Row-reduction steps</sub></td>
    <td align="center"><img src="docs/screenshots/circuits.png" width="220"><br><sub>Resistors &amp; circuits</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/response.png" width="220"><br><sub>Frequency response</sub></td>
    <td align="center"><img src="docs/screenshots/programmer.png" width="220"><br><sub>Programmer calculator</sub></td>
    <td align="center"><img src="docs/screenshots/converter.png" width="220"><br><sub>Unit converter</sub></td>
    <td align="center"><img src="docs/screenshots/light.png" width="220"><br><sub>Light theme</sub></td>
  </tr>
</table>

## Getting started

Requirements: Flutter (stable), the Android SDK, and an emulator or a phone.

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

## Building an APK

```sh
flutter build apk --release --split-per-abi
```

Most phones need `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

Install over USB (USB debugging enabled, `android-tools` installed):

```sh
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Or copy the APK to the phone and open it in the Files app. Raise the number after `+` in `pubspec.yaml` (`version: 1.0.0+N`) for every build you install over an older one.

Release builds are signed with Flutter's debug key. An APK built on another machine (including CI) has a different key, so uninstall the app before switching between them. This also clears saved variables and history.

The app icon sources are in `assets/icon/`. After changing them, run `dart run flutter_launcher_icons`.

## Continuous integration

Every push to `main` runs `flutter analyze` and `flutter test`, then builds a release APK. If analyze or the tests fail, nothing is built. The APK is available as an artifact on the run in the **Actions** tab.

## Project structure

```
lib/
  main.dart                  calculator screen, tools menu
  calculator.dart            evaluation, solving, number formatting
  src/                       parser, rational, complex, plot, response
  graph_screen.dart          2D graphing and complex plane
  matrix.dart, matrix_screen.dart    matrices and Gauss steps
  elimination.dart           Gaussian elimination and equation parsing
  response_screen.dart       frequency response
  stats*.dart, bitcalc.dart, programmer_screen.dart
  units.dart, converter_screen.dart
  components.dart, components_screen.dart   E-series, colour code, circuits
  efield.dart, efield_screen.dart           electric field visualiser
  haptics.dart               vibration feedback
  app_theme.dart             theme, accent colours, settings
test/                        unit tests for the engine and tools
assets/icon/                 app icon sources
docs/screenshots/            README images
```

## Known limits

- Numbers are 64-bit doubles (about 15–16 significant digits, range up to about 1.8×10³⁰⁸). Exact fractions are available for rational arithmetic only.
- Gauss step output needs real numbers (no complex cells).

## AI disclosure

Most of the code in this project was written with the help of an AI assistant (Anthropic's Claude), working from my feature requests. I directed the design, tested the app on an emulator and a real phone, and fixed the problems I found, but the code was not hand-written line by line, and not every line has been independently reviewed.

## Accuracy disclaimer

EngCalc is a hobby project and comes with no warranty. Results come from 64-bit floating-point arithmetic and numerical methods (root finding, integration, eigenvalues and so on) that can be inaccurate in edge cases. Do not rely on it for safety-critical, medical, structural or financial work without checking the results independently. Bug reports are welcome as issues.

## License

MIT, see [LICENSE](LICENSE).