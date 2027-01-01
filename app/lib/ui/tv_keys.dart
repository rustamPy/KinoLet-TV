import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Search's own keys on a TV, as in Kinolet: the results stay in sight while typing. The field above
/// them still opens the TV's keyboard (its voice, other languages).
class TvKeys extends StatefulWidget {
  const TvKeys({super.key, required this.onType, required this.onDelete, required this.onClear});
  final void Function(String s) onType;
  final VoidCallback onDelete, onClear;

  static const across = 6;
  static const russian = 'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ123';
  static const latin = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890';

  @override
  State<TvKeys> createState() => _TvKeysState();
}

class _TvKeysState extends State<TvKeys> {
  bool _latin = false;

  @override
  Widget build(BuildContext context) {
    const gap = 5.0;
    final keys = _latin ? TvKeys.latin : TvKeys.russian, rows = keys.length ~/ TvKeys.across;
    return NoFocusRing(
      child: LayoutBuilder(builder: (context, box) {
        final h = ((box.maxHeight - gap * rows) / (rows + 1)).clamp(28.0, 44.0);
        final w = (box.maxWidth - gap * (TvKeys.across - 1)) / TvKeys.across, wide = (box.maxWidth - gap * 3) / 4;
        Widget line(List<Widget> keys) => Padding(
              padding: const EdgeInsets.only(bottom: gap),
              child: Row(spacing: gap, children: keys),
            );
        return Column(mainAxisSize: MainAxisSize.min, children: [
          for (var r = 0; r < rows; r++)
            line([
              for (final c in keys.substring(r * TvKeys.across, (r + 1) * TvKeys.across).split(''))
                _Key(Text(c), label: c, width: w, height: h, onTap: () => widget.onType(c.toLowerCase())),
            ]),
          line([
            _Key(Text(_latin ? 'АБВ' : 'ABC', style: const TextStyle(fontSize: 14)),
                label: _latin ? 'Русские буквы' : 'Латинские буквы', width: wide, height: h, onTap: () => setState(() => _latin = !_latin)),
            _Key(const Text('Пробел', style: TextStyle(fontSize: 14)), label: 'Пробел', width: wide, height: h, onTap: () => widget.onType(' ')),
            _Key(const Icon(CupertinoIcons.delete_left, size: 19), label: 'Стереть букву', width: wide, height: h, onTap: widget.onDelete),
            _Key(const Text('Сброс', style: TextStyle(fontSize: 14)), label: 'Очистить', width: wide, height: h, onTap: widget.onClear),
          ]),
        ]);
      }),
    );
  }
}

class _Key extends StatefulWidget {
  const _Key(this.face, {required this.label, required this.width, required this.height, required this.onTap});
  final Widget face;
  final String label;
  final double width, height;
  final VoidCallback onTap;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (f) => setState(() => _on = f),
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: K.quick,
            width: widget.width,
            height: widget.height,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: _on ? K.amber : K.night, borderRadius: BorderRadius.circular(8)),
            child: IconTheme(
              data: IconThemeData(color: _on ? K.ink : K.screen),
              child: DefaultTextStyle(style: K.label.copyWith(fontSize: 18, color: _on ? K.ink : K.screen), child: widget.face),
            ),
          ),
        ),
      );
}
