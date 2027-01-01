import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../core/people.dart';
import '../main.dart' show navKey;
import 'avatar.dart';
import 'player_host.dart';
import 'theme.dart';

/// "Who is watching?": at launch when there are several, and from the profile.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  bool busy = false;

  Future<void> _pick(String id) async {
    if (busy) return;
    busy = true;
    await usePerson(id);
    busy = false;
  }

  Future<void> _add() async {
    if (busy) return;
    busy = true;
    await usePerson(await People.shared.add());
    busy = false;
    // The name and the picture right away, over the new one's own home screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = navKey.currentContext;
      if (c != null && c.mounted) editProfile(c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final people = People.shared;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ListenableBuilder(
              listenable: people,
              builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Кто смотрит?', textAlign: TextAlign.center, style: K.headline),
                const SizedBox(height: 36),
                Wrap(alignment: WrapAlignment.center, spacing: 20, runSpacing: 20, children: [
                  for (final id in people.ids)
                    if (people.look(id) case final p)
                      _tile(
                        key: ValueKey(id),
                        autofocus: id == people.now,
                        name: p.nick.isEmpty ? 'Без ника' : p.nick,
                        picture: Avatar(avatar: p.avatar, nick: p.nick, uid: p.uid, size: 104),
                        onTap: () => _pick(id),
                      ),
                  if (people.ids.length < People.most)
                    _tile(
                      name: 'Добавить',
                      picture: Container(
                        width: 104,
                        height: 104,
                        decoration: const BoxDecoration(color: K.slate, shape: BoxShape.circle),
                        child: const Icon(CupertinoIcons.add, size: 40, color: K.muted),
                      ),
                      onTap: _add,
                    ),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile({Key? key, bool autofocus = false, required String name, required Widget picture, required VoidCallback onTap}) =>
      InkWell(
        key: key,
        autofocus: autofocus,
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 148,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              picture,
              const SizedBox(height: 14),
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: K.label),
            ]),
          ),
        ),
      );
}

/// Another person watches: the film of the one before closes first and keeps its place for them.
Future<void> usePerson(String id) async {
  if (PlayerHost.active && id != People.shared.now) {
    PlayerHost.closeAndLeave();
    for (var i = 0; i < 2; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
  }
  navKey.currentState?.popUntil((r) => r.isFirst);
  People.shared.use(id);
}
