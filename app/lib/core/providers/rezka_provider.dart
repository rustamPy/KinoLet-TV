import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../models.dart';
import 'site_provider.dart';
import 'rezka_playback.dart';

class RezkaProvider extends SiteProvider {
  const RezkaProvider();

  @override
  String get id => 'rezka';
  @override
  String get base => 'https://rezka.ag';
  @override
  List<SiteCategory> get rows => const [
    SiteCategory('Фильмы', '/films/'),
    SiteCategory('Сериалы', '/series/'),
    SiteCategory('Мультфильмы', '/cartoons/'),
    SiteCategory('Аниме', '/animation/'),
  ];
  @override
  List<(String, List<SiteCategory>)> get groups => [('HDRezka', rows)];
  @override
  List<String> suggestions(int year, Iterable<String> genres) => [for (final row in rows) '${row.path}page/2/'];

  @override
  String search(String query, int page) =>
      '$base/search/?do=search&subaction=search&search_start=$page&story=${Uri.encodeQueryComponent(query)}';

  static String _text(Element? node) => node?.text.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
  static String _year(String text) => RegExp(r'(?:19|20)\d{2}').firstMatch(text)?[0] ?? '';

  @override
  PageData parse(String source, String url) {
    final doc = html.parse(source);
    final page = Uri.parse(url);
    String resolve(String? raw, {bool image = false}) {
      if (raw == null || raw.trim().isEmpty) return '';
      final uri = Uri.tryParse(raw.trim());
      if (uri == null) return '';
      final link = page.resolveUri(uri);
      if (link.scheme != 'https' || (!image && link.origin != base)) return '';
      return link.toString();
    }

    String poster(Element? img) => resolve(img?.attributes['data-src'] ?? img?.attributes['src'], image: true);

    final cards = <String, MediaItem>{};
    final carousel = <String, MediaItem>{};
    final featured = doc
        .querySelectorAll('.b-newest_slider .b-content__inline_item, #newest-slider .b-content__inline_item')
        .toSet();
    for (final node in doc.querySelectorAll('.b-content__inline_item')) {
      final link = node.querySelector('.b-content__inline_item-link a');
      final href = resolve(link?.attributes['href'] ?? node.attributes['data-url']);
      final title = _text(link);
      if (href.isEmpty || title.isEmpty) continue;
      final info = _text(node.querySelector('.b-content__inline_item-link div'));
      final episode = _text(node.querySelector('.info'));
      final thumb = poster(node.querySelector('img'));
      final list = featured.contains(node) ? carousel : cards;
      list[href] = MediaItem(
        url: href,
        title: title,
        poster: thumb,
        thumb: thumb,
        year: _year(info),
        genre: [
          if (href.contains('/cartoons/')) 'мультфильм',
          if (href.contains('/animation/')) 'аниме',
          if (info.contains(',')) info.split(',').last.trim(),
        ].join(', '),
        info: [if (href.contains('/series/')) 'сериал', episode, info].where((s) => s.isNotEmpty).join(' '),
      );
    }

    final title = _text(doc.querySelector('.b-post__title h1, h1.b-post__title'));
    MediaDetail? detail;
    if (title.isNotEmpty && page.origin == base) {
      final fields = <String, String>{};
      for (final row in doc.querySelectorAll('.b-post__info tr')) {
        final cells = row.querySelectorAll('td');
        if (cells.length >= 2) fields[_text(cells.first).split(':').first.trim()] = _text(cells.last);
      }
      final cover = poster(doc.querySelector('.b-sidecover img, .b-post__cover img'));
      detail = MediaDetail(
        title: title,
        year: _year(fields['Дата выхода'] ?? fields['Год'] ?? ''),
        poster: cover.isEmpty
            ? resolve(doc.querySelector('meta[property="og:image"]')?.attributes['content'], image: true)
            : cover,
        country: fields['Страна'] ?? '',
        genre: fields['Жанр'] ?? '',
        director: fields['Режиссер'] ?? fields['Режиссёр'] ?? '',
        actors: fields['В ролях актеры'] ?? '',
        quality: fields['В качестве'] ?? '',
        imdb: _text(doc.querySelector('.imdb .bold')),
        kp: _text(doc.querySelector('.kp .bold')),
        summary: _text(doc.querySelector('.b-post__description_text')),
        age: int.tryParse(RegExp(r'\d+').firstMatch(fields['Возраст'] ?? '')?[0] ?? '') ?? 0,
        players: [PlayerTab(name: 'HDRezka', source: id, url: url, rezka: RezkaPlayback.read(doc))],
        related: cards.values.toList(),
      );
    }
    final current =
        int.tryParse(page.queryParameters['search_start'] ?? RegExp(r'/page/(\d+)').firstMatch(page.path)?[1] ?? '') ??
        1;
    final next = doc
        .querySelectorAll('.b-navigation a[href], a[rel="next"]')
        .any(
          (a) =>
              a.attributes['rel'] == 'next' ||
              int.tryParse(_text(a)) == current + 1 ||
              a.classes.contains('b-navigation__next'),
        );
    return PageData(
      cards: (cards.isEmpty ? carousel : cards).values.toList(),
      carousel: carousel.values.toList(),
      next: next,
      detail: detail,
    );
  }
}
