import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../core/evening.dart';
import '../core/models.dart';
import 'art.dart';
import 'theme.dart';
import 'widgets.dart';

void openEvening(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EveningScreen()));

/// "What to watch tonight": a few choices, and three titles that suit them.
class EveningScreen extends StatefulWidget {
  const EveningScreen({super.key});

  @override
  State<EveningScreen> createState() => _EveningScreenState();
}

class _EveningScreenState extends State<EveningScreen> {
  // Kept while the app runs: the next evening begins with the same wishes.
  static EveningKind kind = EveningKind.film;
  static EveningGenre? genre;
  static EveningYears? years;
  static double rating = 0;

  final _results = GlobalKey(), _first = FocusNode(debugLabel: 'evening'), _again = FocusNode(debugLabel: 'others');
  Evening? _evening;
  List<MediaItem>? found;
  Object? error;
  bool busy = false;
  int _turn = 0;

  @override
  void dispose() {
    _first.dispose();
    _again.dispose();
    super.dispose();
  }

  void _wish(VoidCallback change) => setState(() {
        change();
        _turn++;
        _evening = null;
        found = null;
        error = null;
        busy = false;
      });

  Future<void> _find() async {
    if (busy) return;
    final e = _evening ??= Evening(kind: kind, genre: genre, years: years, rating: rating);
    final turn = ++_turn;
    setState(() {
      busy = true;
      error = null;
    });
    List<MediaItem>? got;
    Object? failed;
    try {
      got = await e.next();
    } catch (x) {
      failed = x;
    }
    if (!mounted || turn != _turn) return;
    setState(() {
      busy = false;
      error = failed;
      if (got != null) found = got;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _results.currentContext;
      if (!mounted || c == null || !c.mounted) return;
      Scrollable.ensureVisible(c, duration: K.move, curve: K.ease, alignment: 1);
      if (got?.isNotEmpty ?? false) _first.requestFocus();
    });
  }

  Widget _row<T>(String title, List<(String, T)> all, T now, void Function(T) pick) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 84, child: Text(title, style: const TextStyle(fontSize: 13, color: AppColors.secondary))),
          Expanded(
            child: SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(vertical: 4), children: [
                for (final (name, v) in all)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(label: Text(name), selected: v == now, onSelected: (_) => _wish(() => pick(v))),
                  ),
              ]),
            ),
          ),
        ]),
      );

  Widget _film(MediaItem m, FocusNode? node) => Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 112, child: Focus(focusNode: node, skipTraversal: true, onFocusChange: (on) {
            // The card inside takes the remote.
            if (on && node!.hasPrimaryFocus) node.nextFocus();
          }, child: PosterCard(m))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: K.label.copyWith(fontSize: 16)),
              const SizedBox(height: 4),
              MetaLine(kp: m.kp, words: [m.year]),
              const SizedBox(height: 4),
              Text(m.summary.isEmpty ? m.genre : m.summary,
                  maxLines: 5, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.35, color: AppColors.secondary)),
            ]),
          ),
          const SizedBox(width: 12),
        ]),
      );

  Widget _answer() {
    final films = found;
    if (busy) {
      return const SizedBox(
          height: 168, child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 12),
        Text('Ищу то, что ты ещё не видел', style: TextStyle(color: AppColors.secondary)),
      ])));
    }
    if (error != null) return Text('$error', style: const TextStyle(color: AppColors.secondary));
    if (films == null) return const SizedBox();
    if (films.isEmpty) {
      return Text(_evening!.over ? 'Больше ничего не нашлось. Измени год, жанр или рейтинг.' : 'Пока не нашлось. Нажми «Другие», поищу дальше.',
          style: const TextStyle(color: AppColors.secondary));
    }
    final cards = [for (final (i, m) in films.indexed) _film(m, i == 0 ? _first : null)];
    if (MediaQuery.sizeOf(context).width < 720) {
      return Column(children: [for (final c in cards) Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [c]))]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ...cards,
      for (var i = films.length; i < Evening.count; i++) const Spacer(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final offered = EveningYears.offered(DateTime.now(), kind);
    // Chosen for films and not there for series.
    final year = offered.where((y) => y.title == years?.title).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Что посмотреть вечером')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _row('Что', [for (final k in EveningKind.values) (k.title, k)], kind, (k) {
            kind = k;
            if (!EveningYears.offered(DateTime.now(), k).any((y) => y.title == years?.title)) years = null;
          }),
          _row<String?>('Жанр', [('Любой', null), for (final g in EveningGenre.all) (g.title, g.title)], genre?.title,
              (t) => genre = EveningGenre.all.where((g) => g.title == t).firstOrNull),
          _row<String?>('Год', [('Любой', null), for (final y in offered) (y.title, y.title)], year?.title,
              (t) => years = offered.where((y) => y.title == t).firstOrNull),
          // HDRezka's lists come without ratings.
          if (Evening.rated)
            _row<double>('Рейтинг', const [('Любой', 0), ('От 6', 6), ('От 7', 7), ('От 8', 8)], rating, (r) => rating = r),
          const SizedBox(height: 10),
          FilledButton.icon(
            focusNode: _again,
            autofocus: true, // one press of OK is enough for an answer
            onPressed: _evening?.over ?? false ? null : _find,
            icon: Icon(found == null ? CupertinoIcons.sparkles : CupertinoIcons.arrow_2_circlepath, size: 18),
            label: Text(found == null ? 'Подобрать' : 'Другие'),
          ),
          const SizedBox(height: 14),
          KeyedSubtree(key: _results, child: SizedBox(width: double.infinity, child: _answer())),
        ]),
      ),
    );
  }
}
