import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinolet/core/library.dart';
import 'package:kinolet/core/models.dart';
import 'package:kinolet/core/taste.dart';

MediaItem film(String title, String genre, {String year = '2020', String kp = '7.0'}) =>
    MediaItem(url: 'https://x.test/$title', title: title, genre: genre, year: year, kp: kp);

LibraryEntry entry(MediaItem m, WatchStatus s, {int? stars, double daysAgo = 1}) => LibraryEntry(
    media: m, status: s, kind: MediaKind.of(m), added: nowRef() - daysAgo * 86400, updated: nowRef() - daysAgo * 86400, stars: stars);

WatchEntry watch(MediaItem m, double part, {double daysAgo = 1}) => WatchEntry(
    media: m,
    episode: EpisodeRef(season: 0, number: '1', title: m.title),
    position: 6000 * part,
    duration: 6000,
    updated: nowRef() - daysAgo * 86400);

void main() {
  final pool = [
    for (var i = 0; i < 10; i++) film('Космос $i', 'фантастика, боевик', kp: '7.${i % 10}'),
    for (var i = 0; i < 10; i++) film('Слёзы $i', 'мелодрама, драма', kp: '7.${i % 10}'),
    for (var i = 0; i < 10; i++) film('Страх $i', 'ужасы', kp: '7.${i % 10}'),
  ];
  String kind(MediaItem m) => m.title.split(' ').first;

  test('no history: nothing for you, new films by rating', () {
    final t = Taste.read([], []);
    expect(t.forYou(pool), isEmpty);
    final n = t.newFilms([film('Старый', 'драма', year: '1990', kp: '9'), film('Слабый', 'драма', year: '2026', kp: '4'), film('Сильный', 'драма', year: '2026', kp: '8'), film('Сериал', 'драма', year: '1-2 сезон', kp: '9')], year: 2027);
    expect([for (final m in n) m.title], ['Сильный', 'Слабый']);
  });

  test('follows what was liked, and stays away from what was not', () {
    final t = Taste.read([
      entry(film('Дюна', 'фантастика, боевик'), WatchStatus.completed, stars: 10),
      entry(film('Пила', 'ужасы'), WatchStatus.completed, stars: 1),
    ], []);
    final l = t.forYou(pool, year: 2027);
    expect(l.first.title, 'Космос 9');
    expect(l.map(kind).toSet(), {'Космос'});
  });

  test('a mark says more than the status; the latest more than the old', () {
    final sad = film('А', 'мелодрама, драма'), space = film('Б', 'фантастика, боевик');
    final t = Taste.read([entry(sad, WatchStatus.completed, daysAgo: 400), entry(space, WatchStatus.completed)], []);
    expect(kind(t.forYou(pool).first), 'Космос');
    final low = Taste.read([entry(sad, WatchStatus.completed, stars: 2), entry(space, WatchStatus.watching)], []);
    expect(low.forYou(pool).map(kind), isNot(contains('Слёзы')));
  });

  test('a film left at once is no liking; history alone is enough', () {
    final x = film('Вий', 'ужасы');
    expect(Taste.read([entry(x, WatchStatus.watching)], [watch(x, .02)]).known, isFalse);
    expect(kind(Taste.read([], [watch(x, .9)]).forYou(pool).first), 'Страх');
  });

  test('never what is in the list or was watched, under another address too', () {
    final t = Taste.read([entry(pool[9], WatchStatus.planned)], [watch(pool[8], .9)]);
    final copy = MediaItem(url: 'https://x.test/other', title: 'КОСМОС 9', genre: 'фантастика, боевик', year: '2020', kp: '9');
    final l = t.forYou([...pool, copy]);
    expect(l.map((m) => m.title.toLowerCase()), isNot(anyElement(anyOf('космос 9', 'космос 8'))));
    expect(l, isNotEmpty);
  });

  test('like one title: the site\'s similar first, unless known to share nothing', () {
    final x = film('Аватар', 'фантастика, боевик');
    final t = Taste.read([entry(x, WatchStatus.completed)], []);
    final bare = MediaItem(url: 'https://x.test/a2', title: 'Аватар 2', year: '2022');
    final l = t.like(x, pool, [bare, pool[3], pool[15]]);
    expect(l.take(2).map((m) => m.title), containsAll(['Аватар 2', 'Космос 3']));
    expect(l.map(kind), isNot(contains('Слёзы')));
  });

  // KINOLET_HOME=folder with home_flutter.json, library.json and details.json: shows what would be chosen.
  final real = Platform.environment['KINOLET_HOME'];
  test('on real lists', () {
    dynamic j(String n) => jsonDecode(File('$real/$n').readAsStringSync());
    MediaItem item(Object? m) => MediaItem.fromJson((m! as Map).cast<String, dynamic>());
    final h = j('Kinolet/home_flutter.json') as Map, d = j('details.json') as Map;
    final all = [...h['latest'] as List, for (final r in (h['rows'] as Map).values) ...r as List, ...h['carousel'] as List].map(item).toList();
    final t = Taste.read([for (final e in (j('Kinolet/library.json') as Map).values) LibraryEntry.fromJson(e)!],
        [for (final e in j('Kinolet/history2.json') as List) WatchEntry.fromJson(e)!]);
    List<MediaItem> near(String u) => [for (final r in (d[u]?['related'] as List? ?? [])) item(r)];
    void show(String n, List<MediaItem> l) => stdout.writeln('$n\n${[for (final m in l.take(10)) '   ${m.title} · ${m.year} · ${m.genre} · ${m.kp}'].join('\n')}');
    stdout.writeln('LIKED ${[for (final l in t.liked.take(8)) '${l.media.title} ${l.weight.toStringAsFixed(1)}']}');
    show('FOR YOU', t.forYou(all, similar: near));
    show('NEW', t.newFilms(all));
    for (final l in t.liked.take(2)) {
      show('LIKE ${l.media.title}', t.like(l.media, all, near(l.media.url)));
    }
  }, skip: real == null);
}
