import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'diag.dart';
import 'models.dart';
import 'site.dart';

/// HDRezka's titles that only its paying viewers can watch. The site's lists don't tell them from
/// the others, only a title's own page does: so the pages are asked for in the background, one
/// at a time, and what they said is kept.
class Premium extends ChangeNotifier {
  Premium._();
  static final shared = Premium._();

  static const _site = 'https://rezka.ag/', _key = 'premium.known', _hideKey = 'settings.hidePremium';
  static const _max = 5000;

  /// A new film is often paid for a while and free later; a free one stays so.
  static const _paidFor = Duration(days: 2), _freeFor = Duration(days: 30);

  static bool isRezka(String url) => url.startsWith(_site);

  /// The chosen catalogue has such titles at all.
  static bool get here => SiteClient.provider.id == 'rezka';

  SharedPreferences? _p;

  /// By the title's number: when it was looked at (hours since 1970), below zero for a paid one.
  final _known = <String, int>{};
  bool hide = false;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    hide = _p!.getBool(_hideKey) ?? false;
    try {
      _known.addAll(Map<String, int>.from(jsonDecode(_p!.getString(_key) ?? '{}') as Map));
    } catch (_) {}
  }

  void setHide(bool v) {
    hide = v;
    _p?.setBool(_hideKey, v);
    notifyListeners();
  }

  static String _id(String url) => RegExp(r'/(\d+)-[^/]*$').firstMatch(url)?[1] ?? url;
  static int get _now => DateTime.now().millisecondsSinceEpoch ~/ Duration.millisecondsPerHour;

  /// Null: not known yet.
  bool? paid(String url) {
    if (!isRezka(url)) return false;
    final v = _known[_id(url)];
    return v == null ? null : v < 0;
  }

  bool _old(String url) {
    final v = _known[_id(url)];
    return v == null || _now - v.abs() > (v < 0 ? _paidFor : _freeFor).inHours;
  }

  /// What a title's page said.
  void note(String url, bool paid) {
    if (!isRezka(url)) return;
    final id = _id(url), was = _known.remove(id);
    _known[id] = paid ? -_now : _now;
    while (_known.length > _max) {
      _known.remove(_known.keys.first);
    }
    if (was == null || (was < 0) != paid) _tell();
    _save ??= Timer(const Duration(seconds: 3), () {
      _save = null;
      _p?.setString(_key, jsonEncode(_known));
    });
  }

  Timer? _save, _telling;

  /// Several answers at once redraw the lists once.
  void _tell() => _telling ??= Timer(const Duration(milliseconds: 250), () {
        _telling = null;
        notifyListeners();
      });

  /// [items] as the lists show them. With paid ones hidden, only as far as all are known: a card
  /// that went away under the remote would take its place with it, so the rest come as they are
  /// looked at.
  List<MediaItem> shown(List<MediaItem> items) {
    if (!hide || !here) return items;
    final out = <MediaItem>[];
    for (final (i, m) in items.indexed) {
      final p = paid(m.url);
      if (p == null && !_missed(m.url)) {
        for (final (n, x) in items.skip(i).indexed) {
          ask(x.url, place: i + n);
        }
        break;
      }
      if (_old(m.url)) ask(m.url, place: 1000 + i);
      if (p != true) out.add(m);
    }
    return out;
  }

  /// [shown] left some of [items] for later.
  bool waiting(List<MediaItem> items) => hide && here && items.any((m) => paid(m.url) == null && !_missed(m.url));

  // ---- looking at the pages

  final _queue = <String, int>{};
  String? _asked;

  /// The site refused lately: nothing waits for its answers, and it is left alone for a while.
  bool _down = false;
  final _tries = <String, int>{};

  /// Asked faster, the site answers 503, to the player too.
  @visibleForTesting
  Duration pace = const Duration(milliseconds: 1100);
  static const _rest = Duration(seconds: 40);

  bool _missed(String url) => _down || (_tries[url] ?? 0) >= 2;

  /// How a page is looked at; null when it says nothing. Another one in tests.
  @visibleForTesting
  Future<bool?> Function(String url) look = SiteClient.shared.rezkaPaid;

  /// Looks at [url] unless it is known; the smallest [place] first.
  void ask(String url, {int place = 0}) {
    if (!isRezka(url) || !_old(url) || (_tries[url] ?? 0) >= 2 || _asked == url) return;
    final was = _queue[url];
    if (was == null || place < was) _queue[url] = place;
    if (!_going) scheduleMicrotask(_go);
  }

  bool _going = false;

  Future<void> _go() async {
    if (_going) return;
    _going = true;
    while (_queue.isNotEmpty) {
      final url = _asked = _queue.entries.reduce((a, b) => b.value < a.value ? b : a).key;
      _queue.remove(url);
      // Known by now: its page was opened, or came for its cover.
      if (!_old(url)) continue;
      var wait = pace;
      try {
        final paid = await look(url);
        if (paid == null) throw SiteError.noStream; // not the title's page
        _down = false;
        _tries.remove(url);
        note(url, paid);
      } catch (e) {
        // The site's rest is not the title's fault.
        final n = identical(e, SiteError.busy) ? 0 : _tries[url] = (_tries[url] ?? 0) + 1;
        if (n < 2) _queue[url] = 2000;
        _down = true;
        wait = _rest;
        Diag.log('premium', 'refused', {'left': _queue.length, 'error': '$e'});
        _tell();
      }
      _asked = null;
      await Future<void>.delayed(wait);
    }
    _going = false;
  }
}
