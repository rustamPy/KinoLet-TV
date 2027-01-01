import 'dart:async';

import '../diag.dart';
import '../models.dart';

/// How much a request can wait: [play] is a title opened by hand and its video, [look] a list or a
/// search on screen, [idle] what nobody asked for (covers, suggestions, paid marks).
enum RezkaNeed { play, look, idle }

/// One queue for everything asked of HDRezka. It shuts out an address that asks a lot at once: then
/// not only lists are gone, but the video too.
class RezkaGate {
  RezkaGate({
    this.gaps = const {
      RezkaNeed.play: Duration(milliseconds: 200),
      RezkaNeed.look: Duration(milliseconds: 500),
      RezkaNeed.idle: Duration(milliseconds: 1500),
    },
    this.rest = const Duration(seconds: 30),
  });
  static final shared = RezkaGate();

  /// From the start of one request to the start of the next.
  final Map<RezkaNeed, Duration> gaps;

  /// After the first refusal; twice as long after each next one, up to sixteen times.
  final Duration rest;

  final _waiting = <(RezkaNeed, Completer<void>)>[];
  DateTime _last = DateTime(0), _closed = DateTime(0);
  int _running = 0, _refusals = 0;
  Timer? _timer;

  /// The site refused lately.
  bool get resting => DateTime.now().isBefore(_closed);

  Future<T> run<T>(RezkaNeed need, Future<T> Function() ask) async {
    // Nobody waits for it: not now, rather than in a queue for minutes.
    if (need == RezkaNeed.idle && resting) throw SiteError.busy;
    // Refused just now, the lists would only make it longer. A video is tried always.
    if (need == RezkaNeed.look && resting && _refusals > 1) throw SiteError.busy;
    final turn = Completer<void>();
    _waiting.add((need, turn));
    _next();
    await turn.future;
    try {
      if (need == RezkaNeed.idle && resting) throw SiteError.busy;
      final r = await ask();
      _refusals = 0;
      _closed = DateTime(0);
      return r;
    } on SiteError catch (e) {
      if (identical(e, SiteError.busy) && !(need == RezkaNeed.idle && resting)) _refused();
      rethrow;
    } finally {
      _running--;
      _next();
    }
  }

  void _refused() {
    // Those sent together are refused together: one refusal.
    if (resting) return;
    _closed = DateTime.now().add(rest * (1 << _refusals.clamp(0, 4)));
    _refusals++;
    Diag.log('site', 'rezka-rest', {'refusals': _refusals, 'waiting': _waiting.length});
    for (final w in _waiting.where((w) => w.$1 == RezkaNeed.idle).toList()) {
      _waiting.remove(w);
      w.$2.completeError(SiteError.busy);
    }
  }

  /// [due]: the wait is over, whatever the clock says (a TV sets its own after it starts).
  void _next({bool due = false}) {
    _timer?.cancel();
    _timer = null;
    if (_waiting.isEmpty) return;
    var at = 0;
    for (var i = 1; i < _waiting.length; i++) {
      if (_waiting[i].$1.index < _waiting[at].$1.index) at = i;
    }
    final (need, turn) = _waiting[at];
    // One at a time; what is opened by hand doesn't wait for the one under way.
    if (_running >= (need == RezkaNeed.play ? 2 : 1)) return;
    final left = gaps[need]! - DateTime.now().difference(_last);
    if (!due && left > Duration.zero) {
      _timer = Timer(left > gaps[need]! ? gaps[need]! : left, () => _next(due: true));
      return;
    }
    _waiting.removeAt(at);
    _running++;
    _last = DateTime.now();
    turn.complete();
    _next();
  }
}
