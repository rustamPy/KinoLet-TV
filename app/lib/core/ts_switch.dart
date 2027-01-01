import 'dart:typed_data';

/// One picture of a piece: where its packets are, when it is shown and decoded (1/90000 s).
class _Shot {
  _Shot(this.pts, this.dts);
  final int pts, dts;
  final packets = <int>[];
  bool key = false;
}

class _Ts {
  _Ts(this.data, this.video, this.shots);
  final Uint8List data;
  final int video;
  final List<_Shot> shots;

  static const size = 188;

  static int pid(Uint8List d, int o) => (d[o + 1] & 0x1f) << 8 | d[o + 2];
  static bool starts(Uint8List d, int o) => d[o + 1] & 0x40 != 0;

  /// Where the packet's own bytes begin; its end when it has none.
  static int payload(Uint8List d, int o) => switch (d[o + 3] >> 4 & 3) {
        1 => o + 4,
        3 => (o + 5 + d[o + 4]).clamp(o, o + size),
        _ => o + size,
      };

  static _Ts? read(Uint8List d) {
    if (d.isEmpty || d.length % size != 0) return null;
    int? map, video;
    final shots = <_Shot>[];
    for (var o = 0; o < d.length; o += size) {
      if (d[o] != 0x47) return null;
      final id = pid(d, o), q = payload(d, o), end = o + size;
      if (id == 0 && map == null && starts(d, o)) {
        final t = q + 1 + d[q];
        if (t + 12 > end) return null;
        map = (d[t + 10] & 0x1f) << 8 | d[t + 11];
      } else if (id == map && video == null && starts(d, o)) {
        final t = q + 1 + d[q];
        if (t + 12 > end) return null;
        final stop = t + 3 + ((d[t + 1] & 0xf) << 8 | d[t + 2]) - 4;
        for (var i = t + 12 + ((d[t + 10] & 0xf) << 8 | d[t + 11]); i + 5 <= stop && i + 5 <= end;) {
          if (d[i] == 0x1b) video ??= (d[i + 1] & 0x1f) << 8 | d[i + 2]; // H.264
          i += 5 + ((d[i + 3] & 0xf) << 8 | d[i + 4]);
        }
        if (video == null) return null;
      } else if (id == video) {
        if (starts(d, o)) {
          if (q + 19 > end || d[q] != 0 || d[q + 1] != 0 || d[q + 2] != 1 || d[q + 7] & 0x80 == 0) return null;
          final pts = _time(d, q + 9);
          shots.add(_Shot(pts, d[q + 7] & 0x40 != 0 ? _time(d, q + 14) : pts));
        } else if (shots.isEmpty) {
          return null; // the piece begins in the middle of a picture
        }
        shots.last.packets.add(o);
      }
    }
    if (video == null || shots.isEmpty) return null;
    final t = _Ts(d, video, shots);
    for (final s in shots) {
      s.key = t._whole(s);
    }
    return t;
  }

  static int _time(Uint8List d, int i) =>
      (d[i] >> 1 & 7) << 30 | d[i + 1] << 22 | (d[i + 2] >> 1) << 15 | d[i + 3] << 7 | d[i + 4] >> 1;

  /// A picture that needs no other, with the description of the stream before it.
  bool _whole(_Shot s) {
    var zeros = 0, described = false, next = false;
    for (final o in s.packets.take(12)) {
      var i = payload(data, o);
      if (o == s.packets.first) i += 9 + data[i + 8];
      for (; i < o + size; i++) {
        final b = data[i];
        if (next) {
          next = false;
          final kind = b & 0x1f;
          if (kind == 7) described = true;
          if (kind == 5) return described;
          if (kind == 1) return false;
        }
        if (b == 1 && zeros >= 2) next = true;
        zeros = b == 0 ? zeros + 1 : 0;
      }
    }
    return false;
  }
}

/// The same few seconds of a film in two qualities as one piece: [a] up to a picture that needs no
/// other, [b] from it on. Pieces don't begin with such a picture, and changed between them the film
/// stood still for a second or two. The sound is the same in both, [b]'s is taken. Null when they
/// can't be joined.
Uint8List? switchTs(Uint8List a, Uint8List b) {
  final x = _Ts.read(a), y = _Ts.read(b);
  if (x == null || y == null || x.video != y.video) return null;
  // Best where both have one: nothing of either is lost then.
  final keys = {for (final s in x.shots) if (s.key) s.pts};
  var at = y.shots.indexWhere((s) => s.key && keys.contains(s.pts));
  if (at < 0) at = y.shots.indexWhere((s) => s.key);
  if (at < 0) return null;
  final from = y.shots[at];
  final before = x.shots.takeWhile((s) => s.pts < from.pts && s.dts < from.dts).toList();
  final out = BytesBuilder();
  var count = a[x.shots.first.packets.first + 3] & 0xf, first = true;
  void video(Uint8List d, int o) {
    final p = Uint8List.fromList(Uint8List.sublistView(d, o, o + _Ts.size));
    // Numbered anew: a break in the numbers reads as a loss.
    if (!first && p[3] & 0x10 != 0) count = (count + 1) & 0xf;
    first = false;
    p[3] = p[3] & 0xf0 | count;
    out.add(p);
  }

  final shotOf = {for (final (i, s) in y.shots.indexed) s.packets.first: i};
  var now = -1, sent = 0;
  for (var o = 0; o < b.length; o += _Ts.size) {
    if (_Ts.pid(b, o) != y.video) {
      out.add(Uint8List.sublistView(b, o, o + _Ts.size));
      continue;
    }
    final begins = shotOf[o];
    if (begins != null) {
      now = begins;
      while (sent < before.length && (now >= at || before[sent].dts <= y.shots[now].dts)) {
        for (final p in before[sent++].packets) {
          video(a, p);
        }
      }
    }
    if (now >= at) video(b, o);
  }
  return out.takeBytes();
}
