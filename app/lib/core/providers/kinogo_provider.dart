import '../models.dart';
import '../parser.dart';
import 'site_provider.dart';

class KinogoProvider extends SiteProvider {
  const KinogoProvider();

  @override
  String get id => 'kinogo';
  @override
  String get base => 'https://kinogo-films.vip';
  @override
  bool get supportsSort => true;
  @override
  String cacheKey(String key) => key;
  @override
  List<(String, List<SiteCategory>)> get groups => catalogGroups;
  @override
  List<SiteCategory> get rows => const [
    SiteCategory('Популярные фильмы', '/collections/35-populjarnye-filmy/'),
    SiteCategory('Популярные сериалы', '/collections/2-populjarnye-serialy/'),
    SiteCategory('Новые сериалы', '/serialy/'),
    SiteCategory('Мультфильмы', '/multfilmy/'),
    SiteCategory('Аниме', '/anime/'),
  ];

  @override
  List<String> suggestions(int year, Iterable<String> genres) => [
    for (final n in ['', 'page/2/']) ...['/filmy/filmy-$year/$n', '/filmy/filmy-${year - 1}/$n'],
    for (final n in [2, 3]) '/collections/35-populjarnye-filmy/page/$n/',
    '/collections/2-populjarnye-serialy/page/2/',
    ...genres,
  ];

  @override
  String search(String query, int page) =>
      '$base/index.php?do=search&subaction=search&search_start=$page&full_search=0'
      '&result_from=${(page - 1) * 10 + 1}&story=${Uri.encodeQueryComponent(query)}';

  @override
  PageData parse(String source, String url) => SiteParser.parse(source, url);
}
