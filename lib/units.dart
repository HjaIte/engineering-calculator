import 'dart:math' as math;

class UnitDef {
  UnitDef(this.name, this.symbol, this.toBase, this.fromBase);

  final String name;
  final String symbol;
  final double Function(double) toBase;
  final double Function(double) fromBase;
}

class UnitCategory {
  UnitCategory(this.name, this.units);

  final String name;
  final List<UnitDef> units;

  double convert(double x, int from, int to) =>
      units[to].fromBase(units[from].toBase(x));
}

UnitDef _lin(String name, String symbol, double k) =>
    UnitDef(name, symbol, (x) => x * k, (b) => b / k);

double _db(double ratio, double factor) =>
    ratio > 0 ? factor * math.log(ratio) / math.ln10 : double.nan;

/// Logarithmic unit: value = factor·log10(quantity / ref).
UnitDef _dbUnit(String name, String symbol, double factor, double ref) =>
    UnitDef(name, symbol, (x) => ref * math.pow(10, x / factor).toDouble(),
        (b) => _db(b / ref, factor));

final List<UnitCategory> unitCategories = [
  UnitCategory('Length', [
    _lin('Metre', 'm', 1),
    _lin('Kilometre', 'km', 1000),
    _lin('Centimetre', 'cm', 0.01),
    _lin('Millimetre', 'mm', 1e-3),
    _lin('Micrometre', 'µm', 1e-6),
    _lin('Nanometre', 'nm', 1e-9),
    _lin('Inch', 'in', 0.0254),
    _lin('Foot', 'ft', 0.3048),
    _lin('Yard', 'yd', 0.9144),
    _lin('Mile', 'mi', 1609.344),
    _lin('Mil (thou)', 'mil', 2.54e-5),
    _lin('Nautical mile', 'nmi', 1852),
  ]),
  UnitCategory('Mass', [
    _lin('Kilogram', 'kg', 1),
    _lin('Gram', 'g', 1e-3),
    _lin('Milligram', 'mg', 1e-6),
    _lin('Microgram', 'µg', 1e-9),
    _lin('Tonne', 't', 1000),
    _lin('Pound', 'lb', 0.45359237),
    _lin('Ounce', 'oz', 0.028349523125),
  ]),
  UnitCategory('Temperature', [
    UnitDef('Kelvin', 'K', (x) => x, (b) => b),
    UnitDef('Celsius', '°C', (x) => x + 273.15, (b) => b - 273.15),
    UnitDef('Fahrenheit', '°F', (x) => (x - 32) * 5 / 9 + 273.15,
        (b) => (b - 273.15) * 9 / 5 + 32),
  ]),
  UnitCategory('Time', [
    _lin('Second', 's', 1),
    _lin('Millisecond', 'ms', 1e-3),
    _lin('Microsecond', 'µs', 1e-6),
    _lin('Nanosecond', 'ns', 1e-9),
    _lin('Minute', 'min', 60),
    _lin('Hour', 'h', 3600),
    _lin('Day', 'd', 86400),
    _lin('Week', 'wk', 604800),
    _lin('Year (365.25 d)', 'yr', 31557600),
  ]),
  UnitCategory('Frequency', [
    _lin('Hertz', 'Hz', 1),
    _lin('Kilohertz', 'kHz', 1e3),
    _lin('Megahertz', 'MHz', 1e6),
    _lin('Gigahertz', 'GHz', 1e9),
    _lin('Angular frequency', 'rad/s', 1 / (2 * math.pi)),
    _lin('Revolutions per minute', 'rpm', 1 / 60),
  ]),
  UnitCategory('Angle', [
    _lin('Radian', 'rad', 1),
    _lin('Degree', '°', math.pi / 180),
    _lin('Gradian', 'gon', math.pi / 200),
    _lin('Turn', 'turn', 2 * math.pi),
    _lin('Arcminute', '′', math.pi / 10800),
    _lin('Arcsecond', '″', math.pi / 648000),
  ]),
  UnitCategory('Area', [
    _lin('Square metre', 'm²', 1),
    _lin('Square centimetre', 'cm²', 1e-4),
    _lin('Square millimetre', 'mm²', 1e-6),
    _lin('Square kilometre', 'km²', 1e6),
    _lin('Square inch', 'in²', 6.4516e-4),
    _lin('Square foot', 'ft²', 0.09290304),
    _lin('Acre', 'ac', 4046.8564224),
    _lin('Hectare', 'ha', 1e4),
    _lin('Circular mil', 'cmil', math.pi / 4 * 2.54e-5 * 2.54e-5),
  ]),
  UnitCategory('Volume', [
    _lin('Cubic metre', 'm³', 1),
    _lin('Litre', 'L', 1e-3),
    _lin('Millilitre', 'mL', 1e-6),
    _lin('US gallon', 'gal', 3.785411784e-3),
    _lin('US fluid ounce', 'fl oz', 2.95735295625e-5),
    _lin('Cubic inch', 'in³', 1.6387064e-5),
    _lin('Cubic foot', 'ft³', 0.028316846592),
  ]),
  UnitCategory('Speed', [
    _lin('Metre per second', 'm/s', 1),
    _lin('Kilometre per hour', 'km/h', 1 / 3.6),
    _lin('Mile per hour', 'mph', 0.44704),
    _lin('Knot', 'kn', 1852 / 3600),
    _lin('Foot per second', 'ft/s', 0.3048),
  ]),
  UnitCategory('Force', [
    _lin('Newton', 'N', 1),
    _lin('Kilonewton', 'kN', 1e3),
    _lin('Pound-force', 'lbf', 4.4482216152605),
    _lin('Kilogram-force', 'kgf', 9.80665),
    _lin('Dyne', 'dyn', 1e-5),
  ]),
  UnitCategory('Pressure', [
    _lin('Pascal', 'Pa', 1),
    _lin('Kilopascal', 'kPa', 1e3),
    _lin('Megapascal', 'MPa', 1e6),
    _lin('Bar', 'bar', 1e5),
    _lin('Millibar', 'mbar', 100),
    _lin('Atmosphere', 'atm', 101325),
    _lin('PSI', 'psi', 6894.757293168),
    _lin('mm of mercury', 'mmHg', 133.322387415),
    _lin('Torr', 'Torr', 101325 / 760),
  ]),
  UnitCategory('Energy', [
    _lin('Joule', 'J', 1),
    _lin('Kilojoule', 'kJ', 1e3),
    _lin('Watt-hour', 'Wh', 3600),
    _lin('Kilowatt-hour', 'kWh', 3.6e6),
    _lin('Calorie', 'cal', 4.184),
    _lin('Kilocalorie', 'kcal', 4184),
    _lin('Electronvolt', 'eV', 1.602176634e-19),
    _lin('BTU', 'BTU', 1055.05585262),
    _lin('Foot-pound', 'ft·lbf', 1.3558179483314004),
  ]),
  UnitCategory('Power', [
    _lin('Watt', 'W', 1),
    _lin('Milliwatt', 'mW', 1e-3),
    _lin('Kilowatt', 'kW', 1e3),
    _lin('Horsepower (mech.)', 'hp', 745.69987158227),
    _dbUnit('dB relative to 1 W', 'dBW', 10, 1),
    _dbUnit('dB relative to 1 mW', 'dBm', 10, 1e-3),
  ]),
  UnitCategory('Voltage', [
    _lin('Volt', 'V', 1),
    _lin('Millivolt', 'mV', 1e-3),
    _lin('Microvolt', 'µV', 1e-6),
    _lin('Kilovolt', 'kV', 1e3),
    _dbUnit('dB relative to 1 V', 'dBV', 20, 1),
    _dbUnit('dB relative to 1 mV', 'dBmV', 20, 1e-3),
    _dbUnit('dB relative to 1 µV', 'dBµV', 20, 1e-6),
  ]),
  UnitCategory('Current', [
    _lin('Ampere', 'A', 1),
    _lin('Milliampere', 'mA', 1e-3),
    _lin('Microampere', 'µA', 1e-6),
    _lin('Nanoampere', 'nA', 1e-9),
    _lin('Kiloampere', 'kA', 1e3),
  ]),
  UnitCategory('Ratio', [
    _lin('Power ratio', '×', 1),
    UnitDef('Voltage ratio', 'V/V', (x) => x * x,
        (b) => b >= 0 ? math.sqrt(b) : double.nan),
    _dbUnit('Decibel', 'dB', 10, 1),
    UnitDef('Neper', 'Np', (x) => math.exp(2 * x),
        (b) => b > 0 ? math.log(b) / 2 : double.nan),
  ]),
  UnitCategory('Wire diameter', [
    _lin('Millimetre', 'mm', 1e-3),
    _lin('Micrometre', 'µm', 1e-6),
    _lin('Mil', 'mil', 2.54e-5),
    _lin('Inch', 'in', 0.0254),
    UnitDef(
      'American wire gauge',
      'AWG',
      (n) => 0.000127 * math.pow(92, (36 - n) / 39).toDouble(),
      (d) => d > 0 ? 36 - 39 * math.log(d / 0.000127) / math.log(92) : double.nan,
    ),
  ]),
];