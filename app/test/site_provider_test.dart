import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vzor/core/parser.dart';
import 'package:vzor/core/providers/site_provider.dart';
import 'package:vzor/core/settings.dart';
import 'package:vzor/core/search.dart';
import 'package:vzor/core/site.dart';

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
    expect(search.queryParameters['story'], 'тест & +');
    expect(search.queryParameters['search_start'], '2');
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

  test('Rezka details use the original page for web playback', () {
    const url = 'https://rezka.ag/films/example.html';
    final detail = rezka
        .parse(
          '<div class="b-post__title"><h1>Фильм</h1></div>'
          '<table class="b-post__info"><tr><td>Дата выхода:</td><td>2026</td></tr></table>'
          '<div class="b-post__description_text">Описание</div>',
          url,
        )
        .detail!;
    expect(detail.year, '2026');
    expect(detail.summary, 'Описание');
    expect(detail.players.single.url, url);
    expect(detail.players.single.source, rezka.id);
    expect(SiteParser.isChallenge('<title>Проверяем, что вы не бот!</title>'), isTrue);
  });
}
