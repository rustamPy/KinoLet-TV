import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinolet/core/models.dart';
import 'package:kinolet/core/providers/rezka_gate.dart';

const _ms = Duration(milliseconds: 1);
RezkaGate _gate() => RezkaGate(gaps: {RezkaNeed.play: _ms * 5, RezkaNeed.look: _ms * 20, RezkaNeed.idle: _ms * 40}, rest: _ms * 150);

void main() {
  test('one at a time and apart; what is opened by hand goes first', () async {
    final g = _gate(), order = <String>[], at = <DateTime>[];
    var now = 0, most = 0;
    Future<void> ask(RezkaNeed n, String name) => g.run(n, () async {
          order.add(name);
          at.add(DateTime.now());
          if (++now > most) most = now;
          await Future<void>.delayed(_ms * 10);
          now--;
        });
    await Future.wait([
      ask(RezkaNeed.idle, 'first'),
      ask(RezkaNeed.idle, 'cover'),
      ask(RezkaNeed.look, 'list'),
      ask(RezkaNeed.look, 'search'),
      ask(RezkaNeed.play, 'film'),
    ]);
    expect(order, ['first', 'film', 'list', 'search', 'cover']);
    expect(most, lessThanOrEqualTo(2));
    expect(at[3].difference(at[2]), greaterThanOrEqualTo(_ms * 18));
    expect(at[4].difference(at[3]), greaterThanOrEqualTo(_ms * 38));
  });

  test('refused, it leaves the site alone, and only a video still tries', () async {
    final g = _gate();
    var asked = 0;
    Future<int> no() async => throw (++asked > 0 ? SiteError.busy : 0);
    await expectLater(g.run(RezkaNeed.look, no), throwsA(SiteError.busy));
    expect(g.resting, isTrue);
    for (var i = 0; i < 20; i++) {
      await expectLater(g.run(RezkaNeed.idle, no), throwsA(SiteError.busy));
    }
    expect(asked, 1);
    // A refusal of another kind is not the site's.
    expect(await g.run(RezkaNeed.play, () async => 7), 7);
    expect(g.resting, isFalse);
    await expectLater(g.run(RezkaNeed.look, () async => throw SiteError.noStream), throwsA(SiteError.noStream));
    expect(g.resting, isFalse);
  });

  test('covers already in the queue are let go when the site refuses', () async {
    final g = _gate();
    var asked = 0;
    Future<int> no() async {
      asked++;
      throw SiteError.busy;
    }

    final all = [for (var i = 0; i < 10; i++) g.run(RezkaNeed.idle, no).then<Object>((v) => v, onError: (Object e) => e)];
    expect(await Future.wait(all), everyElement(SiteError.busy));
    expect(asked, 1);
  });
}
