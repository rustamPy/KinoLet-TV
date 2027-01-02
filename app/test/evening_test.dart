import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinolet/core/evening.dart';
import 'package:kinolet/core/models.dart';

MediaItem film(int i, {String year = '2015', String genre = 'комедия', String kp = '7.5'}) =>
    MediaItem(url: 'https://example.test/$i.html', title: 'Фильм $i', year: year, genre: genre, kp: kp);

PageData page(List<MediaItem> cards, {bool next = false}) => PageData(cards: cards, carousel: const [], next: next);

EveningGenre genre(String title) => EveningGenre.all.firstWhere((g) => g.title == title);

void main() {
  const tens = EveningYears('2010-е', 2010, 2019);

  test('only what was asked for: kind, genre, years, rating', () async {
    final e = Evening(
      kind: EveningKind.film,
      genre: genre('Драма'),
      years: tens,
      rating: 7,
      read: (path, n, sort) async => page([
        film(1, genre: 'драма, комедия'),
        film(2, genre: 'мелодрама'),
        film(3, genre: 'драма', year: '2020'),
        film(4, genre: 'драма', kp: '6.9'),
        film(5, genre: 'драма', year: '1-2 сезон'),
        film(6, genre: 'драма, мультфильм'),
        film(7, genre: 'драма', kp: ''),
      ]),
    );
    expect([for (final m in await e.next()) m.title], ['Фильм 1']);
  });

  test('three at a time, never one twice, until the list ends', () async {
    final asked = <int>[];
    final e = Evening(
      kind: EveningKind.cartoon,
      random: Random(1),
      read: (path, n, sort) async {
        asked.add(n);
        return page([for (var i = 0; i < 4; i++) film(n * 10 + i - (n == 2 ? 10 : 0))], next: n < 3);
      },
    );
    final all = <String>[];
    for (var i = 0; i < 5 && !e.over; i++) {
      final got = await e.next();
      expect(got.length, lessThanOrEqualTo(3));
      all.addAll(got.map((m) => m.url));
    }
    expect(all.toSet().length, all.length);
    expect(all.length, 8); // pages 1 and 2 are the same four
    expect(asked, [1, 2, 3]);
    expect(e.over, isTrue);
  });

  test('a rare wish stops after a few pages and goes on from there', () async {
    var last = 0;
    final e = Evening(
      kind: EveningKind.anime,
      years: tens,
      read: (path, n, sort) async {
        last = n;
        return page([film(n, year: n == 8 ? '2012' : '2024')], next: true);
      },
    );
    expect(await e.next(), isEmpty);
    expect(last, 6);
    expect(e.over, isFalse);
    expect([for (final m in await e.next()) m.title], ['Фильм 8']);
  });

  test('a broken line: an error with nothing found, and the same page again after it', () async {
    var broken = true;
    final asked = <int>[];
    final e = Evening(
      kind: EveningKind.anime,
      read: (path, n, sort) async {
        asked.add(n);
        if (broken) throw Exception('offline');
        return page([film(1)]);
      },
    );
    await expectLater(e.next(), throwsException);
    broken = false;
    expect((await e.next()).length, 1);
    expect(asked, [1, 1]);
  });

  test('the years: not the one just begun, and only single ones for series', () {
    expect(EveningYears.offered(DateTime(2027, 1, 2), EveningKind.film).first.title, '2026');
    expect(EveningYears.offered(DateTime(2027, 3), EveningKind.film).first.title, '2027');
    expect(EveningYears.offered(DateTime(2027, 3), EveningKind.series).every((y) => y.one), isTrue);
  });

  test('a year has its own section, a genre too', () {
    String first({EveningKind kind = EveningKind.film, EveningGenre? g, EveningYears? y}) =>
        Evening(kind: kind, genre: g, years: y).paths.last;
    expect(first(y: const EveningYears('2024', 2024, 2024), g: genre('Ужасы')), '/filmy/filmy-2024/');
    expect(first(kind: EveningKind.series, y: const EveningYears('2024', 2024, 2024)), '/serialy/serialy-2024/');
    expect(first(g: genre('Ужасы')), '/uzhasy/');
    expect(first(kind: EveningKind.anime, g: genre('Ужасы')), '/anime/');
  });
}
