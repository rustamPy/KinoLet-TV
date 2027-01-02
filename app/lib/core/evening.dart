import 'dart:math';

import 'library.dart';
import 'models.dart';
import 'premium.dart';
import 'providers/site_provider.dart';
import 'site.dart';
import 'taste.dart';

/// What is wanted for the evening.
enum EveningKind {
  film('Фильм', '/filmy/', '/films/'),
  series('Сериал', '/serialy/', '/series/'),
  cartoon('Мультфильм', '/multfilmy/', '/cartoons/'),
  anime('Аниме', '/anime/', '/animation/');

  const EveningKind(this.title, this.kinogo, this.rezka);
  final String title, kinogo, rezka;

  /// [m] is of this kind: the genre sections hold all of them together.
  bool has(MediaItem m) {
    final genres = Taste.genresOf(m);
    final anime = genres.any((g) => g.startsWith('аниме')), drawn = genres.any((g) => g.startsWith('мульт'));
    return switch (this) {
      film => !m.isSeries && !anime && !drawn,
      series => m.isSeries && !anime && !drawn,
      cartoon || EveningKind.anime => true, // always read from their own section
    };
  }
}

/// A genre: its name, how the sites begin the word ("драма", "Драмы"), and Kinogo's section.
class EveningGenre {
  const EveningGenre(this.title, this.stem, this.path);
  final String title, stem, path;

  static const all = [
    EveningGenre('Комедия', 'комеди', '/komedia/'),
    EveningGenre('Боевик', 'боевик', '/boevik/'),
    EveningGenre('Триллер', 'триллер', '/trillery/'),
    EveningGenre('Драма', 'драм', '/drama/'),
    EveningGenre('Мелодрама', 'мелодрам', '/melodramy/'),
    EveningGenre('Детектив', 'детектив', '/detektiv/'),
    EveningGenre('Фантастика', 'фантастик', '/fantastika/'),
    EveningGenre('Фэнтези', 'фэнтези', '/fjentezi/'),
    EveningGenre('Приключения', 'приключени', '/prikljuchenija/'),
    EveningGenre('Ужасы', 'ужас', '/uzhasy/'),
    EveningGenre('Криминал', 'криминал', '/kriminal/'),
    EveningGenre('Семейный', 'семейн', '/semejnye/'),
    EveningGenre('Исторический', 'историч', '/istoricheskie/'),
    EveningGenre('Военный', 'военн', '/voennye/'),
    EveningGenre('Биография', 'биограф', '/biografia/'),
    EveningGenre('Документальный', 'документальн', '/dokumentalnye/'),
    EveningGenre('Спорт', 'спорт', '/cportivnye/'),
    EveningGenre('Мюзикл', 'мюзикл', '/mjuzikly/'),
  ];
}

/// From one year to another, both taken in.
class EveningYears {
  const EveningYears(this.title, this.from, this.to);
  final String title;
  final int from, to;
  bool get one => from == to;

  /// The years offered. In January and February the year just begun has next to nothing. Series are
  /// listed by their seasons, without a year: for them only the years the site has a section for.
  static List<EveningYears> offered(DateTime now, EveningKind kind) => [
        for (var y = now.month < 3 ? now.year - 1 : now.year; y >= 2020; y--) EveningYears('$y', y, y),
        if (kind != EveningKind.series) ...const [
          EveningYears('2010-е', 2010, 2019),
          EveningYears('2000-е', 2000, 2009),
          EveningYears('До 2000', 1900, 1999),
        ],
      ];
}

/// Three titles at a time that suit the wish and were not watched yet. Reads the chosen catalogue's
/// own lists one page after another, and only as many as it takes.
class Evening {
  Evening({required this.kind, this.genre, this.years, this.rating = 0, Random? random, Future<PageData> Function(String path, int n, SiteSort sort)? read})
      : _random = random ?? Random(),
        _read = read ?? site;
  final EveningKind kind;
  final EveningGenre? genre;
  final EveningYears? years;

  /// KinoPoisk's, at least; 0: any.
  final double rating;
  final Random _random;

  /// Reads page n of a section (tests give their own).
  final Future<PageData> Function(String path, int n, SiteSort sort) _read;
  static Future<PageData> Function(String path, int n, SiteSort sort) site =
      (path, n, sort) => SiteClient.shared.category(path, n, sort: sort);

  static const count = 3, _pages = 6;
  final _given = <String>{}, _ready = <MediaItem>[];
  /// The sections still being read, each with its next page: they take turns.
  late final _left = [for (final p in paths) (p, 1)];

  /// The list is read to its end and everything that suits was shown.
  bool get over => _left.isEmpty && _ready.isEmpty;

  static bool get _kinogo => SiteClient.provider == SiteProvider.kinogo;

  /// Lists with KinoPoisk's ratings in them.
  static bool get rated => _kinogo;

  /// Kinogo has a section for each of these years.
  bool get _byYear => _kinogo && (years?.one ?? false) && (kind == EveningKind.film || kind == EveningKind.series);

  List<String> get paths {
    if (!_kinogo) return [kind.rezka];
    if (_byYear) return [kind == EveningKind.film ? '/filmy/filmy-${years!.from}/' : '/serialy/serialy-${years!.from}/'];
    final mixed = kind == EveningKind.film || kind == EveningKind.series;
    return [
      // Samsung TVs can't have the site sort: what is popular stands for it, and has older films too.
      if (!SiteClient.canSort && mixed)
        kind == EveningKind.film ? '/collections/35-populjarnye-filmy/' : '/collections/2-populjarnye-serialy/',
      mixed && genre != null ? genre!.path : kind.kinogo,
    ];
  }

  /// Old titles are found among the known ones; with no year named, what people watch now comes first.
  SiteSort get sort => years == null ? SiteSort.trending : SiteSort.famous;

  static double _kp(MediaItem m) => double.tryParse(m.kp.replaceAll(',', '.')) ?? 0;

  /// [m], found in the section [path], is what was asked for.
  bool suits(MediaItem m, String path) {
    if (!kind.has(m) || rating > 0 && _kp(m) < rating) return false;
    final g = genre, y = years;
    if (g != null) {
      final genres = Taste.genresOf(m);
      if (genres.isEmpty ? path != g.path : !genres.any((x) => x.startsWith(g.stem))) return false;
    }
    if (y == null || _byYear) return true;
    final year = Taste.yearOf(m);
    return year != null && year >= y.from && year <= y.to;
  }

  Future<List<MediaItem>> next() async {
    final taste = Taste.read(Library.shared.entries.values, WatchHistory.shared.entries);
    for (var i = 0; i < _pages && _left.isNotEmpty && _ready.length < count * 2; i++) {
      final (path, page) = _left.removeAt(0);
      final PageData p;
      try {
        p = await _read(path, page, sort);
      } catch (_) {
        _left.insert(0, (path, page)); // asked again the next time
        // What was found before the line broke is still an answer.
        if (_ready.isEmpty) rethrow;
        break;
      }
      if (p.next && p.cards.isNotEmpty) _left.add((path, page + 1));
      for (final m in p.cards) {
        // Put off for later is just what an evening is for; the rest of the list was seen or begun.
        final seen = taste.seen(m) && Library.shared.status(m.url) != WatchStatus.planned;
        final paid = Premium.shared.hide && Premium.shared.paid(m.url) == true;
        if (!seen && !paid && suits(m, path) && _given.add(m.url)) _ready.add(m);
      }
    }
    // Better rated ones first, but not the same three every evening.
    final order = {for (final m in _ready) m: _kp(m) + _random.nextDouble() * 2};
    _ready.sort((a, b) => order[b]!.compareTo(order[a]!));
    final out = _ready.take(count).toList();
    _ready.removeRange(0, out.length);
    return out;
  }
}
