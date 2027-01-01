import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../models.dart';
import '../streams.dart';

/// One voice of an HDRezka film or episode. Its links live for about a day and are asked for when
/// it plays: [variants] and [subs] are empty until then.
class RezkaDub extends Dub {
  RezkaDub({required super.name, required String super.key}) : super(variants: [], subs: []);

  DateTime? _at;
  bool get fresh => variants.isNotEmpty && _at != null && DateTime.now().difference(_at!) < const Duration(hours: 2);

  /// Asked for less than a minute ago: new ones would be no better.
  bool get justAsked => _at != null && DateTime.now().difference(_at!) < const Duration(minutes: 1);
  void forget() => _at = null;

  /// The site has no links for this voice here.
  bool refused = false;

  void fill(Map answer) {
    // For paying viewers only: the links then lead to an advertisement of the subscription.
    final paid = '${answer['premium_content']}' == '1' || answer['premium_content'] == true;
    final got = paid ? const <StreamVariant>[] : RezkaPlayback.variants(answer['url']);
    refused = got.isEmpty;
    if (refused) throw SiteError(paid ? RezkaPlayback.premium : RezkaPlayback.refusal(answer) ?? 'HDRezka не отдаёт это видео в этой озвучке');
    variants
      ..clear()
      ..addAll(got);
    subs
      ..clear()
      ..addAll(SubsList.tagged(answer['subtitle']));
    _at = DateTime.now();
  }
}

/// A form sent to the site's player service; the answer is its JSON.
typedef RezkaAsk = Future<Map> Function(Map<String, String> form);

/// HDRezka's own player: what its page says of the voices and episodes, and the links behind them.
class RezkaPlayback {
  static const base = 'https://rezka.ag';
  static const premium = 'На HDRezka это видео только по подписке Premium. Попробуйте каталог Kinogo';

  /// Voices whose episodes are asked for one by one; the others are taken to have them all.
  static const _asked = 6;

  /// What is kept of the page (see [PlayerTab.rezka]): `{id, series, voices: [{key, name, episodes}]}`;
  /// null when the page has no player yet.
  static Map<String, dynamic>? read(Document doc) {
    RegExpMatch? call;
    for (final s in doc.querySelectorAll('script')) {
      call ??= RegExp(r'initCDN(Movies|Series)Events\(\s*(\d+)\s*,\s*(\d+)(?:\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+))?').firstMatch(s.text);
    }
    if (call == null) return null;
    final series = call[1] == 'Series', shown = call[3]!;
    final page = series ? episodeIds(doc) : null;
    final items = doc.querySelectorAll('.b-translator__item[data-translator_id]');
    String flag(Element e, String name) => e.attributes['data-$name'] == '1' ? '1' : '0';
    final voices = <Map<String, dynamic>>[];
    for (final e in items) {
      // For the site's paying viewers only.
      if (e.classes.contains('b-prem_translator')) continue;
      final text = (e.attributes['title'] ?? '').trim();
      final lang = e.querySelector('img[title]')?.attributes['title']?.trim() ?? '';
      final name = [text.isEmpty ? e.text.trim() : text, if (lang.isNotEmpty) '($lang)'].join(' ');
      voices.add({
        'key': [e.attributes['data-translator_id'], if (!series) ...[flag(e, 'camrip'), flag(e, 'ads'), flag(e, 'director')]].join('|'),
        'name': name.isEmpty ? 'Озвучка ${voices.length + 1}' : name,
        if (series && e.classes.contains('active')) 'episodes': page,
      });
    }
    if (items.isEmpty) {
      var name = '';
      for (final row in doc.querySelectorAll('.b-post__info tr')) {
        final text = row.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (text.startsWith('В переводе:')) name = text.substring('В переводе:'.length).trim();
      }
      voices.add({
        'key': [shown, if (!series) ...[call[4] ?? '0', call[5] ?? '0', call[6] ?? '0']].join('|'),
        'name': name.isEmpty ? 'HDRezka' : name,
        if (series) 'episodes': page,
      });
    }
    return {'id': call[2], 'series': series, 'voices': voices};
  }

  /// Whether a title's page has voices only for the site's paying viewers; null when it doesn't
  /// tell. By its text alone: read as a document each would take a TV a good while. The voices
  /// are list items on some pages and links in them on others.
  static bool? paid(String page) {
    final voices = [for (final m in RegExp(r'<[a-z]+\s[^>]*b-translator__item[^>]*>').allMatches(page)) m[0]!];
    return voices.isEmpty ? null : voices.every((v) => v.contains('b-prem_translator'));
  }

  /// The question about the only voice of a page that names none: its answer tells whether it is
  /// paid. Null on a page without a player (not out yet).
  static Map<String, String>? only(String page) {
    final m = RegExp(r'initCDN(Movies|Series)Events\(\s*(\d+)\s*,\s*(\d+)').firstMatch(page);
    if (m == null) return null;
    return {'id': m[2]!, 'translator_id': m[3]!, 'action': m[1] == 'Series' ? 'get_episodes' : 'get_movie'};
  }

  static List<String> episodeIds(Node doc) {
    final ids = <String>{};
    final items = doc is Document
        ? doc.querySelectorAll('.b-simple_episode__item')
        : (doc as DocumentFragment).querySelectorAll('.b-simple_episode__item');
    for (final item in items) {
      final season = int.tryParse(item.attributes['data-season_id'] ?? '');
      final number = int.tryParse(item.attributes['data-episode_id'] ?? '');
      if (season != null && season >= 0 && number != null && number >= 0) ids.add('$season-$number');
    }
    return ids.toList();
  }

  static Future<StreamContent> content(PlayerTab tab, String title, RezkaAsk ask) async {
    final d = tab.rezka;
    if (d == null) throw const SiteError('На HDRezka этого видео пока нет');
    final voices = (d['voices'] as List? ?? const []).cast<Map>();
    if (voices.isEmpty) throw const SiteError(premium);
    List<Dub> dubs(bool Function(Map v) has) => [
          for (final v in voices)
            if (has(v)) RezkaDub(name: '${v['name']}', key: '${v['key']}'),
        ];
    Episode episode(int season, int number, List<Dub> dubs) => Episode(
          season: season,
          number: '$number',
          title: d['series'] == true ? '$number серия' : title,
          sources: [EpisodeSource(provider: Provider.rezka, embed: tab.url, dubs: dubs)],
        );
    if (d['series'] != true) return StreamContent.movie(episode(0, 1, dubs((_) => true)));

    // A voice often lacks the newest episodes, or has more of them than the one shown.
    final has = <Map, Set<String>>{
      for (final v in voices)
        if (v['episodes'] is List) v: {...(v['episodes'] as List).cast<String>()},
    };
    await Future.wait([
      for (final v in voices.where((v) => !has.containsKey(v)).take(_asked))
        () async {
          try {
            final a = await ask({'id': '${d['id']}', 'translator_id': '${v['key']}', 'action': 'get_episodes'});
            final ids = episodeIds(html.parseFragment('${a['episodes'] ?? ''}'));
            if (ids.isNotEmpty) has[v] = ids.toSet();
          } catch (_) {}
        }(),
    ]);
    final seasons = <int, Set<int>>{};
    for (final id in has.values.expand((x) => x)) {
      final m = RegExp(r'^(\d+)-(\d+)$').firstMatch(id);
      if (m != null) (seasons[int.parse(m[1]!)] ??= {}).add(int.parse(m[2]!));
    }
    if (seasons.isEmpty) throw const SiteError('HDRezka не вернула список серий');
    return StreamContent.series([
      for (final s in seasons.keys.toList()..sort())
        Season(s, [
          for (final n in seasons[s]!.toList()..sort()) episode(s, n, dubs((v) => has[v]?.contains('$s-$n') ?? true)),
        ]),
    ]);
  }

  /// What to send for the links of [dub] in [e].
  static Map<String, String> form(String id, Episode e, Dub dub) {
    final k = dub.key!.split('|');
    return {
      'id': id,
      'translator_id': k.first,
      if (k.length == 4) ...{
        'is_camrip': k[1],
        'is_ads': k[2],
        'is_director': k[3],
        'action': 'get_movie',
      } else ...{
        'season': '${e.season}',
        'episode': e.number,
        'action': 'get_stream',
      },
    };
  }

  /// The title's number on the site, from its address (/films/drama/95173-name.html).
  static String idOf(String url) => RegExp(r'/(\d+)-[^/]*$').firstMatch(Uri.parse(url).path)?[1] ?? '';

  /// `[720p]https://….mp4:hls:manifest.m3u8 or https://….mp4,[1080p]…`, the best first. Qualities for
  /// the site's paying viewers are marked with a picture there, and left out here.
  static List<StreamVariant> variants(Object? text) {
    if (text is! String) return const [];
    final out = <int, StreamVariant>{};
    for (final m in RegExp(r'\[([^\]]+)\]([^,\[]+)').allMatches(text)) {
      final height = int.tryParse(RegExp(r'^\s*(\d{3,4})p?\s*$').firstMatch(m[1]!)?[1] ?? '');
      if (height == null) continue;
      final urls = [for (final u in m[2]!.split(' or ')) if (isMedia(u.trim())) u.trim()];
      final hls = urls.where((u) => u.endsWith('.m3u8')).firstOrNull, mp4 = urls.where((u) => u.endsWith('.mp4')).firstOrNull;
      if (hls == null && mp4 == null) continue;
      out[height] ??= StreamVariant(height: height, hls: hls ?? mp4!, mp4: mp4);
    }
    return out.values.toList()..sort((a, b) => b.height.compareTo(a.height));
  }

  static bool isMedia(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        RegExp(r'\.(m3u8|mp4)$', caseSensitive: false).hasMatch(uri.path);
  }

  /// The site's own words for why there is nothing, if it gave any.
  static String? refusal(Map answer) {
    final said = html.parseFragment('${answer['message'] ?? ''}').text?.trim() ?? '';
    return said.isEmpty ? null : 'HDRezka: $said';
  }

  static Map decode(String body) {
    final j = jsonDecode(body);
    if (j is! Map) throw SiteError.noStream;
    return j;
  }
}
