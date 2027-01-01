import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../core/account.dart';
import '../core/profile.dart';
import 'theme.dart';
import 'tv_keys.dart';
import 'widgets.dart';

/// The app's pictures for a profile: an icon on a colour (`p:<icon>:<color>`).
const avatarIcons = <IconData>[
  Icons.movie_rounded,
  Icons.theaters_rounded,
  Icons.local_movies_rounded,
  Icons.live_tv_rounded,
  Icons.videogame_asset_rounded,
  Icons.rocket_launch_rounded,
  Icons.auto_awesome_rounded,
  Icons.bolt_rounded,
  Icons.local_fire_department_rounded,
  Icons.favorite_rounded,
  Icons.pets_rounded,
  Icons.cruelty_free_rounded,
  Icons.music_note_rounded,
  Icons.coffee_rounded,
  Icons.icecream_rounded,
  Icons.nightlight_round,
  Icons.wb_sunny_rounded,
  Icons.eco_rounded,
  Icons.sports_esports_rounded,
  Icons.psychology_rounded,
];

const avatarColors = <Color>[
  Color(0xFFFF7A2E),
  Color(0xFFE5484D),
  Color(0xFFD6409F),
  Color(0xFF8E4EC6),
  Color(0xFF6E56CF),
  Color(0xFF3E63DD),
  Color(0xFF0090FF),
  Color(0xFF00A2C7),
  Color(0xFF12A594),
  Color(0xFF30A46C),
  Color(0xFF8DB600),
  Color(0xFFFFB224),
];

/// A round picture of someone: their photo, one of the app's pictures, or the first letter of the
/// nick on a colour of its own.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.avatar, required this.nick, this.uid = '', this.size = 40});
  final String avatar, nick, uid;
  final double size;

  /// This device's own profile, redrawn when it changes.
  static Widget mine({double size = 40}) => ListenableBuilder(
        listenable: Listenable.merge([Profile.shared, Account.shared]),
        builder: (_, _) => Avatar(
            avatar: Profile.shared.avatar,
            nick: Profile.shared.nick,
            uid: Account.shared.session?.userID ?? '',
            size: size),
      );

  @override
  Widget build(BuildContext context) {
    final a = avatar;
    if (a.startsWith('photo:') && uid.isNotEmpty) {
      return ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: Image.network(Profile.photoUrl(uid, a),
              fit: BoxFit.cover, errorBuilder: (_, _, _) => _letters(), gaplessPlayback: true),
        ),
      );
    }
    final m = RegExp(r'^p:(\d+):(\d+)$').firstMatch(a);
    if (m != null) {
      final icon = avatarIcons[int.parse(m.group(1)!) % avatarIcons.length];
      final color = avatarColors[int.parse(m.group(2)!) % avatarColors.length];
      return _circle(color, Icon(icon, color: Colors.white, size: size * .55));
    }
    final l = RegExp(r'^l:(\d+)$').firstMatch(a);
    if (l != null) return _letters(int.parse(l.group(1)!));
    return _letters();
  }

  Widget _circle(Color c, Widget child) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: child,
      );

  /// The nick's first letter on [colorIndex] (null: a colour of its own from the account).
  Widget _letters([int? colorIndex]) {
    final n = nick.trim();
    final seed = (uid.isNotEmpty ? uid : n).codeUnits.fold<int>(0, (s, c) => (s * 31 + c) & 0x7fffffff);
    final color = avatarColors[(colorIndex ?? seed) % avatarColors.length];
    if (n.isEmpty) return _circle(color, Icon(CupertinoIcons.person_fill, color: Colors.white, size: size * .55));
    return _circle(
        color,
        Text(n.characters.first.toUpperCase(),
            style: TextStyle(color: Colors.white, fontSize: size * .45, fontWeight: FontWeight.w700)));
  }
}

/// Changing the nick and the picture, in one sheet.
/// On a TV a page of its own, with the keys to type with.
Future<void> editProfile(BuildContext context) => Orientation2.tv
    ? Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _ProfileSheet()))
    : showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.bg,
      builder: (_) => const _ProfileSheet(),
    );

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet();

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

enum _Kind { icon, letter, photo }

class _ProfileSheetState extends State<_ProfileSheet> {
  late final nick = TextEditingController(text: Profile.shared.nick);
  _Kind kind = _Kind.icon;
  int icon = 0, color = 0;

  /// The photo's picture value while it stays chosen (`photo:<n>`), kept when switching away and back.
  String photo = '';
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final a = Profile.shared.avatar;
    final p = RegExp(r'^p:(\d+):(\d+)$').firstMatch(a);
    final l = RegExp(r'^l:(\d+)$').firstMatch(a);
    if (p != null) {
      icon = int.parse(p.group(1)!) % avatarIcons.length;
      color = int.parse(p.group(2)!) % avatarColors.length;
    } else if (l != null) {
      kind = _Kind.letter;
      color = int.parse(l.group(1)!) % avatarColors.length;
    } else if (a.startsWith('photo:')) {
      kind = _Kind.photo;
      photo = a;
    } else {
      // Letters with the account's own colour: start from that colour.
      kind = _Kind.letter;
      final uid = Account.shared.session?.userID ?? '';
      final seed = (uid.isNotEmpty ? uid : Profile.shared.nick.trim()).codeUnits.fold<int>(0, (s, c) => (s * 31 + c) & 0x7fffffff);
      color = seed % avatarColors.length;
    }
  }

  /// What is chosen now, as the profile keeps it.
  String get avatar => switch (kind) {
        _Kind.icon => 'p:$icon:$color',
        _Kind.letter => 'l:$color',
        _Kind.photo => photo,
      };

  Future<void> _save() async {
    if (kind == _Kind.photo && photo.isEmpty) {
      setState(() => error = 'Выбери фото или другую картинку');
      return;
    }
    if (busy) return;
    setState(() => busy = true);
    final p = Profile.shared;
    if (nick.text.trim() != p.nick) await p.setNick(nick.text);
    if (avatar != p.avatar) await p.setAvatar(avatar);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickPhoto() async {
    setState(() => error = null);
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    setState(() => busy = true);
    try {
      await Profile.shared.setPhoto(await squarePng(await files.first.readAsBytes(), 160));
      if (!mounted) return;
      setState(() {
        photo = Profile.shared.avatar;
        kind = _Kind.photo;
      });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = Account.shared.session != null;
    final uid = Account.shared.session?.userID ?? '';
    if (Orientation2.tv) return _tv(uid);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
            child: Container(
                width: 36, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 16),
          Center(child: Avatar(avatar: avatar, nick: nick.text, uid: uid, size: 96)),
          const SizedBox(height: 16),
          TextField(
            controller: nick,
            maxLength: 32,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Ник',
              helperText: 'Так тебя видят в комнатах, комментариях и на странице «Моего»',
            ),
          ),
          const SizedBox(height: 12),
          _kinds(),
          const SizedBox(height: 14),
          if (kind == _Kind.icon) ...[_icons(), const SizedBox(height: 14)],
          if (kind != _Kind.photo) ...[
            ..._colors(),
          ] else ...[
            OutlinedButton.icon(
              onPressed: busy || !signedIn ? null : _pickPhoto,
              icon: const Icon(CupertinoIcons.photo, size: 18),
              label: Text(!signedIn
                  ? 'Своё фото можно поставить после входа'
                  : photo.isEmpty
                      ? 'Выбрать фото'
                      : 'Выбрать другое фото'),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(error!, style: const TextStyle(color: Colors.redAccent)),
          ],
          const SizedBox(height: 16),
          FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Сохраняю…' : 'Сохранить')),
        ]),
      ),
    );
  }

  Widget _kinds() => SegmentedButton<_Kind>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(value: _Kind.icon, label: Text('Иконка')),
              const ButtonSegment(value: _Kind.letter, label: Text('Буква')),
              // A TV has no photos of its own; one set on another device stays.
              if (!Orientation2.tv || photo.isNotEmpty) const ButtonSegment(value: _Kind.photo, label: Text('Фото')),
            ],
            selected: {kind},
            onSelectionChanged: (v) => setState(() {
              kind = v.first;
              error = null;
            }),
          );

  Widget _icons() => Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < avatarIcons.length; i++)
                _choice(
                  selected: icon == i,
                  onTap: () => setState(() => icon = i),
                  child: Avatar(avatar: 'p:$i:$color', nick: '', size: 44),
                ),
            ]);

  List<Widget> _colors() => [
            const Text('Цвет', style: TextStyle(color: AppColors.secondary)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < avatarColors.length; i++)
                _choice(
                  selected: color == i,
                  onTap: () => setState(() => color = i),
                  child: Container(width: 30, height: 30, decoration: BoxDecoration(color: avatarColors[i], shape: BoxShape.circle)),
                ),
            ]),
      ];

  /// The nick typed with the page's own keys, as in the search; the pictures beside them.
  Widget _tv(String uid) {
    void type(String s) => setState(() => nick.text = s);
    return Scaffold(
      appBar: AppBar(title: const Text('Ник и картинка')),
      body: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(K.pad, 8, 0, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Ник', style: K.label.copyWith(color: K.muted)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.only(bottom: 6),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: K.amber, width: 2))),
                child: Text(nick.text.isEmpty ? 'Набери ник' : nick.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.card.copyWith(fontSize: 24, height: 1.2, color: nick.text.isEmpty ? K.faint : K.screen)),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: TvKeys(
                  onType: (c) {
                    if (nick.text.characters.length >= 32) return;
                    final first = nick.text.isEmpty || nick.text.endsWith(' ');
                    type(nick.text + (first ? c.toUpperCase() : c));
                  },
                  onDelete: () => type(nick.text.characters.skipLast(1).toString()),
                  onClear: () => type(''),
                ),
              ),
            ]),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(32, 8, 40, 32), children: [
            Row(children: [
              Avatar(avatar: avatar, nick: nick.text, uid: uid, size: 84),
              const SizedBox(width: 24),
              Flexible(child: _kinds()),
            ]),
            const SizedBox(height: 18),
            if (kind == _Kind.icon) ...[_icons(), const SizedBox(height: 14)],
            if (kind != _Kind.photo) ..._colors(),
            if (error != null)
              Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(autofocus: true, onPressed: _save, child: Text(busy ? 'Сохраняю…' : 'Сохранить')),
            ),
          ]),
        ),
      ]),
    );
  }

  /// A control, not only a tap: the remote could not reach these at all.
  Widget _choice({required bool selected, required VoidCallback onTap, required Widget child}) => Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 2),
            ),
            child: child,
          ),
        ),
      );
}

/// [bytes] (any picture) as a [side]×[side] PNG, cut to a square from the middle.
Future<Uint8List> squarePng(Uint8List bytes, int side) async {
  final probe = await (await ui.instantiateImageCodec(bytes)).getNextFrame();
  final w = probe.image.width, h = probe.image.height;
  probe.image.dispose();
  // Decode about the size needed (the shorter side to [side]) instead of the full photo.
  final codec = await ui.instantiateImageCodec(bytes,
      targetWidth: w <= h ? side : null, targetHeight: h < w ? side : null);
  final img = (await codec.getNextFrame()).image;
  final s = img.width < img.height ? img.width : img.height;
  final src = Rect.fromLTWH((img.width - s) / 2, (img.height - s) / 2, s.toDouble(), s.toDouble());
  final rec = ui.PictureRecorder();
  Canvas(rec).drawImageRect(img, src, Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
      Paint()..filterQuality = FilterQuality.high);
  final out = await rec.endRecording().toImage(side, side);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  out.dispose();
  return data!.buffer.asUint8List();
}
