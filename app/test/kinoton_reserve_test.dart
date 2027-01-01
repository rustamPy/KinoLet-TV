import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinolet/core/kinoton_line.dart';

/// A film ten times faster than life: a piece is 0.5 s of it and comes in 0.2 s. The storage goes
/// silent when told to, as KINOGO's does now and then.
class _Storage {
  late final HttpServer server;
  final asked = <int>[];
  Completer<void>? silent;
  static const pieces = 200, size = 200000, each = Duration(milliseconds: 500);

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((q) async {
      try {
        if (q.uri.path.endsWith('.m3u8')) {
          q.response.write('#EXTM3U\n${[for (var i = 0; i < pieces; i++) '#EXTINF:0.5,\nseg-$i.ts'].join('\n')}\n#EXT-X-ENDLIST\n');
          return await q.response.close();
        }
        final n = int.parse(RegExp(r'seg-(\d+)').firstMatch(q.uri.path)![1]!);
        asked.add(n);
        await silent?.future;
        q.response.contentLength = size;
        for (var i = 0; i < 10; i++) {
          q.response.add(Uint8List(size ~/ 10)..fillRange(0, size ~/ 10, n));
          await q.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        await q.response.close();
      } catch (_) {}
    });
  }
}

/// A TV's own player: takes the pieces in order, two kept ahead, one played at a time.
class _Tv {
  _Tv(this.list);
  final List<String> list;
  final c = HttpClient();

  /// Time to the first byte and to the end of a piece.
  Future<(int, int)> take(int n) async {
    final w = Stopwatch()..start();
    final r = await (await c.getUrl(Uri.parse(list[n]))).close();
    int? first;
    var got = 0;
    await for (final x in r) {
      first ??= w.elapsedMilliseconds;
      expect(x.every((b) => b == n % 256), isTrue);
      got += x.length;
    }
    expect(got, _Storage.size);
    return (first!, w.elapsedMilliseconds);
  }

  /// Plays [count] pieces from [from]; the time it stood still after the first picture.
  Future<int> play(int from, int count, {void Function(int n)? at}) async {
    final ready = <int, Future<void>>{};
    void want(int n) => ready[n] ??= (ready[n - 1] ?? Future.value()).then((_) => take(n));
    want(from);
    await ready[from];
    var stood = 0;
    for (var n = from; n < from + count; n++) {
      want(n);
      want(n + 1);
      want(n + 2);
      at?.call(n);
      final w = Stopwatch()..start();
      await ready[n];
      stood += w.elapsedMilliseconds;
      await Future<void>.delayed(_Storage.each);
    }
    return stood;
  }
}

void main() {
  test('a TV plays on through a silent storage, and jumps to what it has at once', () async {
    HttpOverrides.global = null;
    final tv = KinotonLine.ahead;
    KinotonLine.ahead = KinotonLine.tvAhead;
    addTearDown(() => KinotonLine.ahead = tv);
    final storage = _Storage();
    await storage.start();
    final line = KinotonLine.shared..dialer = (_, _, _) => Socket.connect(InternetAddress.loopbackIPv4, storage.server.port);
    final address = await line.openList('http://reserve.test/film.m3u8');
    final text = String.fromCharCodes(await (await (await HttpClient().getUrl(Uri.parse(address))).close()).fold<List<int>>([], (a, b) => a..addAll(b)));
    final player = _Tv([for (final l in text.split('\n')) if (l.startsWith('http')) l]);

    // The storage keeps quiet for 5 s of the 15: ten pieces' time.
    final stood = await player.play(0, 30, at: (n) {
      if (n != 14) return;
      storage.silent = Completer();
      Timer(const Duration(seconds: 5), () {
        storage.silent!.complete();
        storage.silent = null;
      });
    });
    final (backFirst, backAll) = await player.take(26);
    final twice = storage.asked.length - storage.asked.toSet().length;
    final (farFirst, farAll) = await player.take(150);
    // ignore: avoid_print
    print('RESULT stood still $stood ms; back: $backFirst/$backAll ms, asked twice $twice; far: first byte $farFirst, whole $farAll ms');
    expect(stood, lessThan(300));
    expect(backAll, lessThan(60), reason: 'just watched: from memory');
    expect(farFirst, lessThan(150), reason: 'passed on as it comes');
    await storage.server.close(force: true);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
