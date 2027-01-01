import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kinolet/core/account.dart';
import 'package:kinolet/core/library.dart';
import 'package:kinolet/core/models.dart';
import 'package:kinolet/core/people.dart';
import 'package:kinolet/core/profile.dart';
import 'package:kinolet/core/settings.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

MediaItem _film(String n) => MediaItem(url: 'https://example.test/$n.html', title: n);
Map<String, dynamic> _session(String uid) => {
      'accessToken': 'token-$uid', 'refreshToken': 'r', 'userID': uid, 'email': '$uid@example.test', //
      'expiresAt': DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
    };

void main() {
  late Directory dir;
  final people = People.shared, library = Library.shared;

  Future<void> start() async {
    await People.shared.load();
    await Settings.shared.load();
    Tombstones.load();
    WatchHistory.shared.load();
    library.load();
    await Account.shared.load();
    await Profile.shared.load();
  }

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    dir = Directory.systemTemp.createTempSync('kinolet-people');
    PathProviderPlatform.instance = _Paths(dir.path);
    SharedPreferences.setMockInitialValues({'settings.nick': 'Папа', 'profile.avatar': 'p:1:1'});
    await DiskStore.init();
    // As the versions before several people left it.
    File('${DiskStore.dir.path}/library.json').writeAsStringSync(jsonEncode({
      _film('old').url: LibraryEntry(media: _film('old'), status: WatchStatus.planned, kind: MediaKind.movie, added: 1, updated: 1),
    }));
    Account.shared.session = null;
    await start();
  });
  tearDown(() {
    people.use('');
    Account.shared.signOut();
    dir.deleteSync(recursive: true);
  });

  test('each has their own list, marks, nick and choices; the first keeps what was there', () async {
    expect(people.asking, isFalse);
    expect(library.entries.values.single.media.title, 'old');
    library.set(_film('old'), null); // leaves a mark of the removal
    library.set(_film('dad'), WatchStatus.planned);
    Settings.shared.setChoice('m', Provider.kinoton, 'English');
    final id = await people.add();
    expect(people.look(id).nick, 'Зритель 2');
    people.use(id);
    expect(library.entries, isEmpty);
    expect(Tombstones.all, isEmpty);
    expect(Settings.shared.nick, 'Зритель 2');
    expect(Settings.shared.choiceFor('m'), isNull);
    library.set(_film('kid'), WatchStatus.watching);
    await Profile.shared.setNick('Аня');
    await Profile.shared.setAvatar('p:3:2');
    people.use('');
    expect([for (final e in library.entries.values) e.media.title], ['dad']);
    expect(Settings.shared.nick, 'Папа');
    expect(Profile.shared.avatar, 'p:1:1');
    expect(Settings.shared.choiceFor('m')?.dub, 'English');
    expect(people.look(id), (nick: 'Аня', avatar: 'p:3:2', uid: ''));

    // After a restart the last one is remembered, and it is asked who watches.
    people.use(id);
    await start();
    expect(people.asking, isTrue);
    expect(people.now, id);
    expect([for (final e in library.entries.values) e.media.title], ['kid']);

    await people.remove(id);
    expect(people.now, '');
    expect(Directory('${DiskStore.dir.path}/people/$id').existsSync(), isFalse);
    expect([for (final e in library.entries.values) e.media.title], ['dad']);
    expect((await SharedPreferences.getInstance()).getKeys().where((k) => k.contains(id)), isEmpty);
    await people.remove('');
    expect(people.ids, ['']);
  });

  test('a sync under way when another begins to watch touches neither', () async {
    final asked = Completer<void>(), answer = Completer<void>(), writes = <String>[];
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((r) async {
      if (r.method != 'GET') writes.add('${r.method} ${r.uri.path}');
      if (r.uri.path.endsWith('/user_data') && r.method == 'GET') {
        if (!asked.isCompleted) asked.complete();
        await answer.future;
        r.response.write(jsonEncode([
          {
            'updated_at': '2027-01-01T00:00:00Z',
            'data': {'library': {_film('cloud').url: LibraryEntry(media: _film('cloud'), status: WatchStatus.planned, kind: MediaKind.movie, added: 1, updated: 1).toJson()}},
          }
        ]));
      } else {
        r.response.write('[]');
      }
      await r.response.close();
    });
    addTearDown(() => server.close(force: true));
    await Supabase.use('http://127.0.0.1:${server.port}', 'k');
    addTearDown(() => Supabase.use(null, null));
    Account.shared.session = AuthSession.fromJson(_session('dad'));
    final id = await people.add();
    final sync = Account.shared.syncNow();
    await asked.future;
    writes.clear();
    people.use(id);
    expect(Account.shared.session, isNull);
    answer.complete();
    await sync;
    expect(library.entries, isEmpty);
    expect(Account.shared.session, isNull);
    expect(writes, isEmpty);
    people.use('');
    expect([for (final e in library.entries.values) e.media.title], ['old']);
  });

  test('each has their own sign-in; signing out leaves the others signed in', () async {
    File('${DiskStore.dir.path}/${Account.sessionName}').writeAsStringSync(jsonEncode(_session('dad')));
    final id = await people.add();
    File('${People.dir(id).path}/${Account.sessionName}').writeAsStringSync(jsonEncode(_session('kid')));
    HttpOverrides.global = _Offline();
    people.use(id);
    expect(Account.shared.session?.userID, 'kid');
    Account.shared.signOut();
    people.use('');
    expect(Account.shared.session?.userID, 'dad');
    people.use(id);
    expect(Account.shared.session, isNull);
  });
}

class _Offline extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..connectionFactory = (_, _, _) => throw const SocketException('offline');
}
