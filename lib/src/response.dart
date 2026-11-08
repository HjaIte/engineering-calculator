part of '../calculator.dart';

class ResponsePoint {
  const ResponsePoint(this.w, this.db, this.phase);

  /// rad/s for H(s), rad/sample for H(z).
  final double w;
  final double db;

  /// Degrees, unwrapped so it can pass through ±180.
  final double phase;
}

/// Frequency response of H(s) (s = jω) or H(z) (z = e^jω).
class FrequencyResponse {
  FrequencyResponse(String expression,
      {required this.discrete, this.vars = const {}})
      : _src = Calculator._normalize(
            expression.replaceAll('S', 's').replaceAll('Z', 'z')),
        _cvars = Calculator._lift(vars);

  final String _src;
  final bool discrete;
  final Map<String, double> vars;
  final Map<String, Complex> _cvars;
  FormatException? lastError;

  Complex? at(double w) {
    final p = discrete ? Complex(math.cos(w), math.sin(w)) : Complex(0, w);
    try {
      return _ComplexParser(_src, false, {..._cvars, discrete ? 'z' : 's': p})
          .parse();
    } on FormatException catch (e) {
      lastError = e;
      return null;
    }
  }

  double _w(double w0, double w1, double t, bool log) =>
      log ? w0 * math.pow(w1 / w0, t) : w0 + (w1 - w0) * t;

  /// Null if H is defined somewhere in the range, otherwise a message.
  String? problem(double w0, double w1, {bool log = true}) {
    lastError = null;
    for (var i = 0; i <= 30; i++) {
      final h = at(_w(w0, w1, i / 30, log));
      if (h != null && h.isFinite && h.abs > 1e-12) return null;
    }
    return lastError?.message ?? 'Nothing to plot here';
  }

  List<ResponsePoint> sample(double w0, double w1,
      {bool log = true, int n = 400}) {
    final out = <ResponsePoint>[];
    double? prev;
    var offset = 0.0;
    for (var i = 0; i <= n; i++) {
      final w = _w(w0, w1, i / n, log);
      final h = at(w);
      if (h == null || !h.isFinite || h.abs < 1e-12) continue;
      final raw = h.arg * 180 / math.pi;
      if (prev != null) {
        final d = raw - prev;
        if (d > 180) {
          offset -= 360;
        } else if (d < -180) {
          offset += 360;
        }
      }
      prev = raw;
      out.add(ResponsePoint(w, 20 * math.log(h.abs) / math.ln10, raw + offset));
    }
    return out;
  }

  /// Where the magnitude crosses [levelDb] (linear interpolation).
  static List<ResponsePoint> crossings(List<ResponsePoint> p, double levelDb,
      {bool log = true}) {
    final out = <ResponsePoint>[];
    for (var i = 0; i + 1 < p.length; i++) {
      final a = p[i], b = p[i + 1];
      final d0 = a.db - levelDb, d1 = b.db - levelDb;
      if ((d0 <= 0) == (d1 <= 0)) continue;
      final t = d0 / (d0 - d1);
      final w = log ? a.w * math.pow(b.w / a.w, t) : a.w + (b.w - a.w) * t;
      out.add(ResponsePoint(w, levelDb, a.phase + (b.phase - a.phase) * t));
    }
    return out;
  }
}
