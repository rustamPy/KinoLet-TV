import 'dart:math';

/// Which of two qualities the next piece of a film comes in, by how fast pieces come and how much of
/// the film is ready. Starts light, goes up when the line carries the better one with room to spare,
/// and down before the film would stand still.
class QualityPilot {
  QualityPilot({DateTime Function()? clock}) : _now = clock ?? DateTime.now;
  final DateTime Function() _now;

  /// The last pieces: bytes and seconds they took; and bytes per second of film of each quality.
  final _came = <(int, double)>[];
  final _weight = {false: <double>[], true: <double>[]};
  int _falls = 0;
  DateTime? _fellAt, _notBefore;

  /// [bytes] of a piece of [film] seconds came in [took].
  void came(bool high, int bytes, double film, Duration took) {
    if (bytes <= 0 || film <= 0) return;
    _came.add((bytes, max(took.inMilliseconds / 1000, .001)));
    if (_came.length > 4) _came.removeAt(0);
    final w = _weight[high]!..add(bytes / film);
    if (w.length > 6) w.removeAt(0);
  }

  /// Bytes a second the line gives; null when nothing came yet.
  double? get speed => _came.isEmpty ? null : _came.fold(0, (s, x) => s + x.$1) / _came.fold(0.0, (s, x) => s + x.$2);

  static double _mean(List<double> l) => l.reduce((a, b) => a + b) / l.length;

  /// Bytes a second the better quality plays at; about twice the lighter one until some of it came.
  double? get need {
    final h = _weight[true]!, l = _weight[false]!;
    return h.isNotEmpty ? _mean(h) : l.isNotEmpty ? _mean(l) * 2.1 : null;
  }

  /// [was]: the quality of the piece before this one, null when none is (a start, a jump).
  /// [ready]: seconds of film between the picture and this piece.
  bool high({required bool? was, required double ready}) {
    final v = speed, n = need;
    if (was == null) return false;
    if (v == null || n == null) return was;
    final room = v / n;
    if (was) return !(ready < 20 && room < 1.1);
    if (_notBefore != null && _now().isBefore(_notBefore!)) return false;
    return ready >= 12 && room > 1.25 || ready >= 30 && room > 1.1 || ready >= 60 && room > 1;
  }

  /// A piece of the better quality on its way for [waited] seconds won't be here in time. [quiet]:
  /// seconds since anything of it came; how fast it came before that says nothing then.
  bool late({required double waited, required double quiet, required int got, required int due, required double ready}) {
    if (waited < 3) return false;
    // Nothing comes at all: left while the player has not yet taken what is ready.
    if (quiet >= 3) return ready < 14 || quiet > 8 && ready < 30;
    if (due <= 0 || got <= 0) return false;
    final left = (due - got) / (got / waited);
    // Most of it here and the rest coming: the lighter one would not be quicker.
    return left > ready - 5 && (got < due * .6 || left > 6);
  }

  /// Went down: the better one is tried again later, each time a little more so.
  void fell() {
    final now = _now();
    if (_fellAt != null && now.difference(_fellAt!) > const Duration(minutes: 10)) _falls = 0;
    _fellAt = now;
    _notBefore = now.add(Duration(seconds: 30 << min(_falls++, 4)));
  }
}
