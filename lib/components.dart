import 'dart:math' as math;

// ---------------------------------------------------------------- E series

enum ESeries { e6, e12, e24, e48, e96 }

const _e6 = [1.0, 1.5, 2.2, 3.3, 4.7, 6.8];
const _e12 = [1.0, 1.2, 1.5, 1.8, 2.2, 2.7, 3.3, 3.9, 4.7, 5.6, 6.8, 8.2];
const _e24 = [
  1.0, 1.1, 1.2, 1.3, 1.5, 1.6, 1.8, 2.0, 2.2, 2.4, 2.7, 3.0,
  3.3, 3.6, 3.9, 4.3, 4.7, 5.1, 5.6, 6.2, 6.8, 7.5, 8.2, 9.1,
];

/// E48 and E96 are the 3-digit roundings of 10^(i/n).
List<double> _gen(int n) =>
    [for (var i = 0; i < n; i++) (math.pow(10, i / n) * 100).round() / 100];

/// The values 1.00 … 9.xx of one decade.
List<double> eMantissas(ESeries s) {
  switch (s) {
    case ESeries.e6:
      return _e6;
    case ESeries.e12:
      return _e12;
    case ESeries.e24:
      return _e24;
    case ESeries.e48:
      return _gen(48);
    case ESeries.e96:
      return _gen(96);
  }
}

class Nearest {
  const Nearest(this.below, this.above);

  final double below, above;

  double closest(double v) =>
      (v - below).abs() <= (above - v).abs() ? below : above;
}

Nearest nearestE(double v, ESeries s) {
  if (!(v > 0) || !v.isFinite) {
    throw const FormatException('Value must be positive');
  }
  final e = (math.log(v) / math.ln10).floor();
  if (e < -15 || e > 18) {
    throw const FormatException('Value out of range');
  }
  final m = eMantissas(s);
  double? below, above;
  for (var d = e - 1; d <= e + 1; d++) {
    final p = math.pow(10.0, d).toDouble();
    for (final x in m) {
      final c = double.parse((x * p).toStringAsPrecision(6));
      if (c <= v * (1 + 1e-9) && (below == null || c > below)) below = c;
      if (c >= v * (1 - 1e-9) && (above == null || c < above)) above = c;
    }
  }
  if (below == null || above == null) {
    throw const FormatException('Value out of range');
  }
  return Nearest(below, above);
}

// ------------------------------------------------------------ colour code

class BandColor {
  const BandColor(this.name, this.argb);
  final String name;
  final int argb;
}

const bandColors = [
  BandColor('black', 0xFF1B1B1B),
  BandColor('brown', 0xFF8B4513),
  BandColor('red', 0xFFE53935),
  BandColor('orange', 0xFFFB8C00),
  BandColor('yellow', 0xFFFDD835),
  BandColor('green', 0xFF43A047),
  BandColor('blue', 0xFF1E88E5),
  BandColor('violet', 0xFF8E24AA),
  BandColor('grey', 0xFF9E9E9E),
  BandColor('white', 0xFFF5F5F5),
  BandColor('gold', 0xFFD4AF37),
  BandColor('silver', 0xFFC0C0C0),
];

/// Tolerance in % by colour index.
const toleranceByColor = {
  1: 1.0, 2: 2.0, 5: 0.5, 6: 0.25, 7: 0.1, 8: 0.05, 10: 5.0, 11: 10.0,
};

/// Digits and multiplier colour index for [ohms].
({List<int> digits, int mult, double rounded}) bandsFor(double ohms,
    {required int digitCount}) {
  if (!(ohms > 0) || !ohms.isFinite) {
    throw const FormatException('Value must be positive');
  }
  var m = (math.log(ohms) / math.ln10).floor() - (digitCount - 1);
  if (m < -3 || m > 10) {
    throw const FormatException('Out of range for colour bands');
  }
  var d = (ohms / math.pow(10.0, m)).round();
  if (d >= math.pow(10, digitCount)) {
    d = (d / 10).round();
    m += 1;
  }
  if (m < -2 || m > 9) {
    throw const FormatException('Out of range for colour bands');
  }
  final mult = m >= 0 ? m : (m == -1 ? 10 : 11);
  return (
    digits: [
      for (final c in d.toString().padLeft(digitCount, '0').split(''))
        int.parse(c)
    ],
    mult: mult,
    rounded: d * math.pow(10.0, m).toDouble(),
  );
}

double ohmsFromBands(List<int> digits, int mult) {
  var d = 0;
  for (final x in digits) {
    d = d * 10 + x;
  }
  final e = mult <= 9 ? mult : (mult == 10 ? -1 : -2);
  return double.parse((d * math.pow(10.0, e)).toStringAsPrecision(10));
}

// ---------------------------------------------------------- circuit tools

class ToolInput {
  const ToolInput(this.label, this.unit, this.initial);
  final String label, unit, initial;
}

class ToolOutput {
  const ToolOutput(this.label, this.value, this.unit);
  final String label;
  final double value;
  final String unit;
}

class CircuitTool {
  CircuitTool(this.name, this.inputs, this.compute);

  final String name;
  final List<ToolInput> inputs;
  final List<ToolOutput> Function(List<double>) compute;
}

double _db20(double ratio) => 20 * math.log(ratio.abs()) / math.ln10;

final List<CircuitTool> circuitTools = [
  CircuitTool(
    'Voltage divider',
    const [
      ToolInput('Vin', 'V', '5'),
      ToolInput('R1', 'Ω', '10k'),
      ToolInput('R2', 'Ω', '10k'),
    ],
    (v) {
      final i = v[0] / (v[1] + v[2]);
      return [
        ToolOutput('Vout', v[0] * v[2] / (v[1] + v[2]), 'V'),
        ToolOutput('Current', i, 'A'),
        ToolOutput('Total power', v[0] * i, 'W'),
        ToolOutput('Ratio R2/(R1+R2)', v[2] / (v[1] + v[2]), ''),
      ];
    },
  ),
  CircuitTool(
    'RC filter',
    const [ToolInput('R', 'Ω', '1k'), ToolInput('C', 'F', '100n')],
    (v) => [
      ToolOutput('Time constant τ = RC', v[0] * v[1], 's'),
      ToolOutput('Cutoff fc', 1 / (2 * math.pi * v[0] * v[1]), 'Hz'),
      ToolOutput('ωc', 1 / (v[0] * v[1]), 'rad/s'),
    ],
  ),
  CircuitTool(
    'RL filter',
    const [ToolInput('R', 'Ω', '100'), ToolInput('L', 'H', '10m')],
    (v) => [
      ToolOutput('Time constant τ = L/R', v[1] / v[0], 's'),
      ToolOutput('Cutoff fc', v[0] / (2 * math.pi * v[1]), 'Hz'),
    ],
  ),
  CircuitTool(
    'LC resonance',
    const [ToolInput('L', 'H', '10µ'), ToolInput('C', 'F', '100n')],
    (v) => [
      ToolOutput('Resonance f0', 1 / (2 * math.pi * math.sqrt(v[0] * v[1])), 'Hz'),
      ToolOutput('ω0', 1 / math.sqrt(v[0] * v[1]), 'rad/s'),
      ToolOutput('Characteristic Z0', math.sqrt(v[0] / v[1]), 'Ω'),
    ],
  ),
  CircuitTool(
    'Series / parallel',
    const [ToolInput('R1', 'Ω', '1k'), ToolInput('R2', 'Ω', '2.2k')],
    (v) => [
      ToolOutput('Series', v[0] + v[1], 'Ω'),
      ToolOutput('Parallel', v[0] * v[1] / (v[0] + v[1]), 'Ω'),
    ],
  ),
  CircuitTool(
    "Ohm's law",
    const [ToolInput('V', 'V', '5'), ToolInput('R', 'Ω', '220')],
    (v) => [
      ToolOutput('Current', v[0] / v[1], 'A'),
      ToolOutput('Power', v[0] * v[0] / v[1], 'W'),
    ],
  ),
  CircuitTool(
    'LED resistor',
    const [
      ToolInput('Supply', 'V', '5'),
      ToolInput('LED Vf', 'V', '2'),
      ToolInput('LED current', 'A', '20m'),
    ],
    (v) {
      final r = (v[0] - v[1]) / v[2];
      return [
        ToolOutput('Resistor', r, 'Ω'),
        ToolOutput('Power in resistor', v[2] * v[2] * r, 'W'),
        ToolOutput('Next E24 value ≥', nearestE(r, ESeries.e24).above, 'Ω'),
      ];
    },
  ),
  CircuitTool(
    'Op-amp gain',
    const [ToolInput('Rf', 'Ω', '10k'), ToolInput('Rin', 'Ω', '1k')],
    (v) => [
      ToolOutput('Inverting', -v[0] / v[1], 'V/V'),
      ToolOutput('Inverting', _db20(v[0] / v[1]), 'dB'),
      ToolOutput('Non-inverting', 1 + v[0] / v[1], 'V/V'),
      ToolOutput('Non-inverting', _db20(1 + v[0] / v[1]), 'dB'),
    ],
  ),
  CircuitTool(
    'Reactance',
    const [
      ToolInput('f', 'Hz', '1k'),
      ToolInput('C', 'F', '100n'),
      ToolInput('L', 'H', '10m'),
    ],
    (v) => [
      ToolOutput('Capacitor Xc', 1 / (2 * math.pi * v[0] * v[1]), 'Ω'),
      ToolOutput('Inductor XL', 2 * math.pi * v[0] * v[2], 'Ω'),
    ],
  ),
];