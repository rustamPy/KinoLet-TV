import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinolet/core/kinoton_auto.dart';
import 'package:kinolet/core/kinoton_line.dart';
import 'package:kinolet/core/models.dart';
import 'package:kinolet/core/ts_switch.dart';

const _perPiece = 150; // 6 s of 25 pictures

/// A piece as KINOGO cuts them: it does not begin with a whole picture. Each picture carries its
/// number and quality.
Uint8List _ts(int n, bool high) {
  final out = BytesBuilder();
  var cc = 0;
  void packet(int pid, bool start, List<int> body, {int? count}) {
    final room = 184 - body.length;
    out.add([0x47, (start ? 0x40 : 0) | pid >> 8, pid & 0xff, (room > 0 ? 0x30 : 0x10) | (count ?? 0)]);
    if (room > 0) out.add([room - 1, if (room > 1) 0, ...List.filled(max(0, room - 2), 0xff)]);
    out.add(body);
  }

  packet(0, true, [0, 0, 0xb0, 13, 0, 1, 0xc1, 0, 0, 0, 1, 0xef, 0xff, 1, 2, 3, 4]);
  packet(0xfff, true, [0, 2, 0xb0, 23, 0, 1, 0xc1, 0, 0, 0xe1, 0, 0xf0, 0, 0x1b, 0xe1, 0, 0xf0, 0, 0xf, 0xe1, 1, 0xf0, 0, 1, 2, 3, 4]);
  for (var j = 0; j < _perPiece; j++) {
    final t = (n * _perPiece + j) * 3600;
    final key = j % 50 == 20;
    final pes = [
      0, 0, 1, 0xe0, 0, 0, 0x80, 0x80, 5, //
      0x21 | (t >> 30 & 7) << 1, t >> 22 & 0xff, (t >> 15 & 0x7f) << 1 | 1, t >> 7 & 0xff, (t & 0x7f) << 1 | 1,
      0, 0, 1, 9, 0xf0, if (key) ...[0, 0, 1, 0x67, 1, 0, 0, 1, 0x68, 1], 0, 0, 1, key ? 0x65 : 0x41, high ? 0xbb : 0xaa,
    ];
    packet(256, true, [...pes, ...List.filled(184 - pes.length, 0x55)], count: cc++ & 15);
    for (var k = 1; k < (high ? 15 : 7); k++) {
      packet(256, false, List.filled(184, 0x55), count: cc++ & 15);
    }
    if (j % 5 == 0) packet(257, true, List.filled(184, 0x66));
  }
  return out.takeBytes();
}

/// The pictures of a piece in their order: number, whether whole, whether of the better quality.
List<(int, bool, bool)> _pictures(Uint8List d) {
  final out = <(int, bool, bool)>[];
  int? cc;
  for (var o = 0; o < d.length; o += 188) {
    if (((d[o + 1] & 0x1f) << 8 | d[o + 2]) != 256) continue;
    final c = d[o + 3] & 15;
    if (cc != null) expect(c, (cc + 1) & 15, reason: 'a packet lost');
    cc = c;
    if (d[o + 1] & 0x40 == 0) continue;
    final q = o + 4 + (d[o + 3] & 0x20 != 0 ? 1 + d[o + 4] : 0) + 9;
    final t = (d[q] >> 1 & 7) << 30 | d[q + 1] << 22 | (d[q + 2] >> 1) << 15 | d[q + 3] << 7 | d[q + 4] >> 1;
    final key = d[q + 10 + 3] == 0x67;
    out.add((t ~/ 3600, key, d[q + 10 + (key ? 14 : 4)] == 0xbb));
  }
  return out;
}

class _Storage {
  late final HttpServer server;
  final asked = <String>[];

  /// Bytes a second of the whole line; the better quality's server is silent.
  double rate = 0;
  bool bestSilent = false;
  DateTime _free = DateTime.now();

  Future<void> start(int pieces) async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((q) async {
      try {
        if (q.uri.path.endsWith('.m3u8')) {
          q.response.write('#EXTM3U\n${[for (var i = 0; i < pieces; i++) '#EXTINF:6.0,\nseg-$i.ts'].join('\n')}\n#EXT-X-ENDLIST\n');
          return await q.response.close();
        }
        final high = q.uri.path.contains('best');
        asked.add(q.uri.path);
        final d = _ts(int.parse(RegExp(r'seg-(\d+)').firstMatch(q.uri.path)![1]!), high);
        q.response.contentLength = d.length;
        for (var at = 0; at < d.length; at += 8192) {
          while (high && bestSilent) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          final part = Uint8List.sublistView(d, at, min(at + 8192, d.length));
          final now = DateTime.now();
          _free = (_free.isBefore(now) ? now : _free).add(Duration(microseconds: part.length * 1000000 ~/ rate));
          await Future<void>.delayed(_free.difference(now));
          q.response.add(part);
          await q.response.flush();
        }
        await q.response.close();
      } catch (_) {}
    });
  }
}

/// Plays a film of [line] bytes a second (by the second) for [length] s; seconds it stood still and
/// seconds seen in the better quality. [auto]: by the pilot, else the better quality only.
(double, double, int) _watch(double Function(double t) line, double length, {required bool auto}) {
  const low = 275000.0, high = 612000.0; // 2.2 and 4.9 Mbit/s, as measured
  final start = DateTime(2027);
  var now = 0.0, played = 0.0, ready = 0.0, stood = 0.0, best = 0.0;
  var changes = 0;
  bool? was;
  var playing = false;
  final pilot = QualityPilot(clock: () => start.add(Duration(milliseconds: (now * 1000).round())));
  var silent = 0.0;
  while (played < length) {
    if (ready - played > 120) {
      played += 6;
      now += 6;
      continue;
    }
    var h = auto ? pilot.high(was: was, ready: ready - played) : true;
    if (was == true && !h) pilot.fell();
    final began = now;
    var got = 0.0;
    var size = (h ? high : low) * 6;
    while (got < size) {
      const step = .1;
      got += line(now) * step;
      now += step;
      silent = line(now) < 1000 ? silent + step : 0;
      if (playing) {
        if (played + step <= ready) {
          played += step;
        } else {
          stood += step;
        }
      }
      if (auto && h && pilot.late(waited: now - began, quiet: min(silent, now - began), got: got.round(), due: size.round(), ready: ready - played)) {
        pilot.fell();
        h = false;
        got = 0;
        size = low * 6;
      }
    }
    pilot.came(h, size.round(), 6, Duration(milliseconds: ((now - began) * 1000).round()));
    if (was != null && was != h) changes++;
    was = h;
    if (h) best += 6;
    ready += 6;
    playing = true;
  }
  return (stood, best / ready, changes);
}

void main() {
  test('two qualities of a piece become one at a whole picture', () {
    for (final (from, to) in [(false, true), (true, false)]) {
      final p = _pictures(switchTs(_ts(3, from), _ts(3, to))!);
      expect([for (final x in p) x.$1], [for (var i = 450; i < 600; i++) i]);
      final at = p.indexWhere((x) => x.$3 == to);
      expect(at, 20);
      expect(p[at].$2, isTrue);
    }
    expect(switchTs(Uint8List(100), _ts(1, true)), isNull);
  });

  test('the film does not stand still on lines that 1080p does', () {
    final rnd = Random(1);
    final bumpy = [for (var i = 0; i < 400; i++) (250 + rnd.nextInt(900)) * 1000.0];
    final lines = <String, double Function(double)>{
      'fast 10 Mbit/s': (t) => 1250000,
      'as measured 7 Mbit/s': (t) => 875000,
      'bumpy 2-9 Mbit/s': (t) => bumpy[(t ~/ 10) % bumpy.length],
      'weak 3 Mbit/s': (t) => 400000,
      'weak 20 min in 40': (t) => t % 2400 < 1200 ? 400000 : 1000000,
      'silent 40 s every 5 min': (t) => t % 300 > 260 ? 1 : 875000,
    };
    for (final e in lines.entries) {
      final (s0, _, _) = _watch(e.value, 3600, auto: false);
      final (s1, b1, c1) = _watch(e.value, 3600, auto: true);
      // ignore: avoid_print
      print('RESULT ${e.key}: 1080p only stood ${s0.round()} s; auto ${s1.round()} s, ${(b1 * 100).round()}% in 1080p, $c1 changes');
      expect(s1, lessThanOrEqualTo(min(s0, 20) + .2), reason: e.key);
      if (e.key.startsWith('fast') || e.key.startsWith('as')) expect(b1, greaterThan(.95));
    }
  });

  test('starts light, goes up, comes down when the better one falls silent, and nothing is lost', () async {
    HttpOverrides.global = null;
    final tv = KinotonLine.ahead;
    KinotonLine.ahead = KinotonLine.tvAhead;
    addTearDown(() => KinotonLine.ahead = tv);
    final storage = _Storage()..rate = 160000; // the better one plays at 70000
    await storage.start(40);
    final line = KinotonLine.shared..dialer = (_, _, _) => Socket.connect(InternetAddress.loopbackIPv4, storage.server.port);
    final c = HttpClient();
    Future<Uint8List> get(String u) async => (await (await c.getUrl(Uri.parse(u))).close()).fold(BytesBuilder(), (a, b) => a..add(b)).then((b) => b.takeBytes());
    StreamVariant v(String name, int h) => StreamVariant(height: h, hls: 'http://auto.test/$name/film.m3u8');
    final address = await line.openAuto(light: v('light', 720), best: v('best', 1080));
    final list = [for (final l in String.fromCharCodes(await get(address)).split('\n')) if (l.startsWith('http')) l];

    // Plays in real time, two pieces taken ahead, as the TV does.
    final w = Stopwatch()..start();
    final got = <int, Future<Uint8List>>{};
    var played = Duration.zero, stood = Duration.zero, firstAt = Duration.zero;
    final seen = <(int, bool, bool)>[];
    void want(int n) => got[n] ??= (got[n - 1] ?? Future.value(Uint8List(0))).then((_) => get(list[n]));
    for (var n = 0; n < 9; n++) {
      want(n);
      want(n + 1);
      final before = w.elapsed;
      final d = await got[n]!;
      if (n == 0) firstAt = w.elapsed;
      if (n > 0) stood += w.elapsed - before;
      seen.addAll(_pictures(d));
      if (n == 3) storage.bestSilent = true;
      for (var i = 0; i < 24; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        played += const Duration(milliseconds: 250);
        line.readyUntil(address, played);
      }
    }
    final path = [for (var i = 1; i < seen.length; i++) if (seen[i].$3 != seen[i - 1].$3) (seen[i].$1 / 25, seen[i].$3 ? 1080 : 720, seen[i].$2)];
    // ignore: avoid_print
    print('RESULT first piece ${firstAt.inMilliseconds} ms, stood still ${stood.inMilliseconds} ms, changes (second, to, on a whole picture): $path');
    expect([for (final x in seen) x.$1], [for (var i = 0; i < seen.length; i++) i], reason: 'every picture once');
    expect(seen.first.$3, isFalse);
    expect(path.first.$2, 1080);
    expect(path.every((x) => x.$3), isTrue, reason: 'changes only on whole pictures');
    expect(stood.inMilliseconds, lessThan(300));
    expect(line.autoHeight(address, Duration.zero), 720);

    // The next episode, made ready and then opened: its beginning is on the device.
    await line.prepare(v('light2', 720), best: v('best2', 1080));
    line.letGo();
    storage.rate = 1;
    final t = Stopwatch()..start();
    final next = await line.openAuto(light: v('light2', 720), best: v('best2', 1080));
    final first = [for (final l in String.fromCharCodes(await get(next)).split('\n')) if (l.startsWith('http')) l].take(2);
    for (final u in first) {
      expect(_pictures(await get(u)).length, _perPiece);
    }
    // ignore: avoid_print
    print('RESULT next episode: first 12 s here in ${t.elapsedMilliseconds} ms');
    expect(t.elapsedMilliseconds, lessThan(400));
    line.letGo(all: true);
    await storage.server.close(force: true);
  }, timeout: const Timeout(Duration(seconds: 110)));
}
