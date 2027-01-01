import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kinolet/core/parser.dart';
import 'package:kinolet/core/models.dart';
import 'package:kinolet/core/providers/rezka_playback.dart';
import 'package:kinolet/core/providers/site_provider.dart';
import 'package:kinolet/core/settings.dart';
import 'package:kinolet/core/search.dart';
import 'package:kinolet/core/site.dart';

void main() {
  const rezka = SiteProvider.rezka;
  const kinogo = SiteProvider.kinogo;
  test('catalogue change applies on restart and keeps Kinogo cache keys', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = Settings.shared;
    await settings.load();
    expect(SiteClient.provider, kinogo);
    await settings.setSite(rezka);
    expect(SiteClient.provider, kinogo);
    await settings.load();
    expect(SiteClient.base, 'https://rezka.ag');
    expect(SiteClient.canSort, isFalse);
    expect(SiteProvider.forUrl('https://kinogo-films.vip/old.html'), kinogo);
    expect(kinogo.cacheKey('home_flutter'), 'home_flutter');
    expect(rezka.cacheKey('home_flutter'), isNot(kinogo.cacheKey('home_flutter')));
    await settings.setSite(kinogo);
    await settings.load();
  });

  test('site routes and search encoding', () {
    expect(kinogo.category('/filmy/', 2), 'https://kinogo-films.vip/filmy/page/2/');
    expect(Uri.parse(kinogo.search('test', 3)).queryParameters['result_from'], '21');
    expect(rezka.category('/films/', 1), 'https://rezka.ag/films/');
    final search = Uri.parse(rezka.search('тест & +', 2));
    expect(search.path, '/search/');
    expect(search.queryParameters['q'], 'тест & +');
    expect(search.queryParameters['page'], '2');
  });

  test('Rezka lists deduplicate titles and reject off-site links', () {
    const card =
        '<div class="b-content__inline_item"><img data-src="/a.jpg">'
        '<div class="b-content__inline_item-link"><a href="/series/1.html">Тест</a>'
        '<div>2026, США, Драмы</div></div></div>';
    final data = rezka.parse(
      '$card$card${card.replaceAll('/series/', 'https://other.example/')}'
          '<div class="b-navigation"><a href="/page/2/">2</a></div>',
      '${rezka.base}/',
    );
    expect(data.cards.single.poster, 'https://rezka.ag/a.jpg');
    expect(data.cards.single.year, '2026');
    expect(data.cards.single.isSeries, isTrue);
    expect(data.next, isTrue);
    for (final entry in {'cartoons': SearchKind.cartoon, 'animation': SearchKind.anime}.entries) {
      final page = rezka.parse(card.replaceAll('/series/', '/${entry.key}/'), '${rezka.base}/');
      expect(entry.value.matches(page.cards.single), isTrue);
    }
  });

  const script = r"<script>$(function () { sof.tv.";
  Future<Map> none(Map<String, String> form) async => throw StateError('not asked for: $form');

  test('a Rezka film plays in the app, with the voices everyone may hear', () async {
    const url = 'https://rezka.ag/films/drama/95234-example.html';
    final detail = rezka
        .parse(
          '<div class="b-post__title"><h1>Фильм</h1></div>'
          '<table class="b-post__info"><tr><td>Год:</td><td>2026</td></tr></table>'
          '<div class="b-post__description_text">Описание</div>'
          '<ul><li class="b-translator__item b-prem_translator active" data-translator_id="1" title="HDrezka Studio"></li>'
          '<li class="b-translator__item" data-translator_id="47" data-camrip="0" data-ads="1" data-director="0" title="ViruseProject"></li>'
          '<li class="b-translator__item" data-translator_id="56" title="Дубляж"><img title="Украинский"></li></ul>'
          "${script}initCDNMoviesEvents(95234, 47, 0, 0, 0, 'rezka.ag', false, false, {});</script>",
          url,
        )
        .detail!;
    expect(detail.year, '2026');
    expect(detail.summary, 'Описание');
    expect(detail.players.single.url, url);
    expect(detail.players.single.source, rezka.id);
    // From the saved page too.
    final tab = MediaDetail.fromJson((jsonDecode(jsonEncode(detail.toJson())) as Map).cast<String, dynamic>()).players.single;
    final movie = (await RezkaPlayback.content(tab, detail.title, none)).movie!;
    expect(movie.id, '0-1');
    final source = movie.sources.single;
    expect(source.provider, Provider.rezka);
    expect([for (final d in source.dubs) d.name], ['ViruseProject', 'Дубляж (Украинский)']);
    expect(RezkaPlayback.form(RezkaPlayback.idOf(url), movie, source.dubs.first), {
      'id': '95234', 'translator_id': '47', 'is_camrip': '0', 'is_ads': '1', 'is_director': '0', 'action': 'get_movie',
    });
    expect(SiteParser.isChallenge('<title>Проверяем, что вы не бот!</title>'), isTrue);
  });

  test('a Rezka series: each episode with the voices that have it', () async {
    const url = 'https://rezka.ag/series/drama/94965-example.html';
    String li(int season, int episode) =>
        '<li class="b-simple_episode__item" data-season_id="$season" data-episode_id="$episode"></li>';
    final tab = rezka
        .parse(
          '<div class="b-post__title"><h1>Сериал</h1></div>'
          '<ul><li class="b-translator__item active" data-translator_id="35" title="Coldfilm"></li>'
          '<li class="b-translator__item" data-translator_id="316" title="Octopus"></li></ul>'
          '<ul>${li(2, 3)}${li(1, 10)}${li(1, 2)}${li(1, 2)}</ul>'
          "${script}initCDNSeriesEvents(94965, 35, 1, 2, false, 'rezka.ag', false, false, {});</script>",
          url,
        )
        .detail!
        .players
        .single;
    final asked = <Map<String, String>>[];
    final content = await RezkaPlayback.content(tab, 'Сериал', (form) async {
      asked.add(form);
      return {'success': true, 'episodes': '<ul>${li(1, 2)}${li(2, 4)}</ul>'};
    });
    expect(asked, [{'id': '94965', 'translator_id': '316', 'action': 'get_episodes'}]);
    expect(content.episodes.map((e) => e.id), ['1-2', '1-10', '2-3', '2-4']);
    List<String> voices(String id) => [for (final d in content.episodes.firstWhere((e) => e.id == id).sources.single.dubs) d.name];
    expect(voices('1-2'), ['Coldfilm', 'Octopus']);
    expect(voices('1-10'), ['Coldfilm']);
    expect(voices('2-4'), ['Octopus']);
    final last = content.episodes.last;
    expect(RezkaPlayback.form('94965', last, last.sources.single.dubs.single),
        {'id': '94965', 'translator_id': '316', 'season': '2', 'episode': '4', 'action': 'get_stream'});
  });

  test('Rezka links: qualities, subtitles, and nothing of the paid ones', () {
    String at(String n) => 'https://stream.example/$n:2027010216:tok=/$n.mp4';
    final dub = RezkaDub(name: 'Дубляж', key: '56|0|0|0');
    expect(dub.fresh, isFalse);
    dub.fill({
      'url': '[360p]${at('a')}:hls:manifest.m3u8 or ${at('a')},[1080p]${at('c')}:hls:manifest.m3u8 or ${at('c')},'
          '[<span class="pjs-prem-quality">1080p Ultra<img src="https://x/p.svg" alt=""></span>]${at('u')}:hls:manifest.m3u8 or ${at('u')},'
          '[720p]${at('b')}:hls:manifest.m3u8 or ${at('b')}',
      'subtitle': '[Русский]https://s.example/1.vtt,[English]https://s.example/2.vtt',
    });
    expect([for (final v in dub.variants) v.height], [1080, 720, 360]);
    expect(dub.variants.first.hls, '${at('c')}:hls:manifest.m3u8');
    expect(dub.variants.first.mp4, at('c'));
    expect([for (final s in dub.subs) s.name], ['Русский', 'English']);
    expect(dub.fresh, isTrue);
    final paid = RezkaDub(name: 'HDrezka Studio', key: '1|0|0|0');
    expect(() => paid.fill({'success': false, 'message': 'Только для Premium', 'url': false}), throwsA(isA<SiteError>()));
    expect(paid.refused, isTrue);
    // A paid one answers with links too: to an advertisement.
    final advert = RezkaDub(name: 'HDrezka Studio', key: '111|0|0|0');
    expect(() => advert.fill({'success': true, 'premium_content': 1, 'url': '[720p]${at('ad')}:hls:manifest.m3u8 or ${at('ad')}'}),
        throwsA(isA<SiteError>()));
    expect(advert.variants, isEmpty);
    for (final value in ['blob:https://rezka.ag/123', 'https://rezka.ag/a.html', 'file:///a.mp4', '']) {
      expect(RezkaPlayback.isMedia(value), isFalse);
    }
  });

  test('a Rezka title with no player, or only a paid one, says so', () async {
    final tab = rezka.parse('<h1 class="b-post__title">Сериал</h1>', 'https://rezka.ag/series/1-test.html').detail!.players.single;
    expect(tab.rezka, isNull);
    await expectLater(RezkaPlayback.content(tab, '', none), throwsA(isA<SiteError>()));
    final paid = PlayerTab(name: 'HDRezka', source: 'rezka', url: tab.url, rezka: {'id': '1', 'series': false, 'voices': []});
    await expectLater(RezkaPlayback.content(paid, '', none), throwsA(isA<SiteError>()));
  });

  test('a Rezka page tells whether every voice is a paid one', () {
    String a(String more, {bool link = true}) => link
        ? '<li><a title="x" class="b-translator__items$more" data-translator_id="1">x</a><a class="b-translator__item$more" data-translator_id="1">x</a></li>'
        : '<li title="x" class="b-translator__item$more" data-translator_id="1">x</li>';
    const paid = ' b-prem_translator';
    for (final link in [true, false]) {
      expect(RezkaPlayback.paid('${a('$paid active', link: link)}${a(paid, link: link)}'), isTrue);
      expect(RezkaPlayback.paid('${a('$paid active', link: link)}${a('', link: link)}'), isFalse);
    }
    // One voice, not named: its own answer tells. The call's last "true" is not about money.
    const one = "sof.tv.initCDNMoviesEvents(834, 110, 0, 1, false, 'rezka.ag', false, true, {});";
    expect(RezkaPlayback.paid(one), isNull);
    expect(RezkaPlayback.only(one), {'id': '834', 'translator_id': '110', 'action': 'get_movie'});
    expect(RezkaPlayback.only('<h1 class="b-post__title">Скоро</h1>'), isNull);
  });
}
