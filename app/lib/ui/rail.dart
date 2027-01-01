import 'package:flutter/material.dart';

import 'splash.dart' show KinoletMark;
import 'theme.dart';
import 'widgets.dart';

/// The menu at the left. On a TV only its icons, as in Kinolet: with the remote on it, it opens over
/// the page and shows the names. With touch or a mouse the names are always under the icons.
class SideRail extends StatefulWidget {
  const SideRail({super.key, required this.scope, required this.onKey, required this.items, required this.at, required this.onSelect});
  final FocusScopeNode scope;
  final FocusOnKeyEventCallback onKey;
  final List<({Widget icon, String label})> items;
  final int at;
  final void Function(int i) onSelect;

  @override
  State<SideRail> createState() => _SideRailState();
}

class _SideRailState extends State<SideRail> {
  int? _on;
  bool get _tv => Orientation2.tv;
  bool get _open => _tv && _on != null;

  @override
  Widget build(BuildContext context) => Stack(children: [
        // The page steps back while the rail is open.
        if (_tv)
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _open ? 1 : 0,
              duration: K.move,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [K.ink, Color(0xFC07080C), Color(0xA607080C), Color(0x4D07080C)], stops: [0, .22, .6, 1])),
                child: SizedBox.expand(),
              ),
            ),
          ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: FocusScope(
            node: widget.scope,
            onKeyEvent: widget.onKey,
            // The items show the remote's place themselves.
            child: NoFocusRing(
              child: Material(
                color: _open ? Colors.transparent : K.ink,
                child: SafeArea(
                  right: false,
                  child: AnimatedContainer(
                    duration: K.move,
                    curve: K.ease,
                    width: _open ? 232 : K.rail,
                    padding: EdgeInsets.fromLTRB(_tv ? 18 : 0, 30, 0, 24),
                    child: Column(crossAxisAlignment: _tv ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
                      Padding(padding: EdgeInsets.only(left: _tv ? 6 : 0), child: const KinoletMark(size: 30)),
                      const Spacer(),
                      for (final (i, x) in widget.items.indexed) _tv ? _row(i, x.icon, x.label) : _tile(i, x.icon, x.label),
                      const Spacer(flex: 2),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);

  Widget _press(int i, String label, Widget child) => Semantics(
        button: true,
        selected: i == widget.at,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: () => widget.onSelect(i),
          onFocusChange: (f) => setState(() => f ? _on = i : _on == i ? _on = null : null),
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: child,
        ),
      );

  Widget _row(int i, Widget icon, String label) {
    final on = _on == i, here = i == widget.at, ink = on ? K.ink : here ? K.amber : K.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: _press(
        i,
        label,
        AnimatedContainer(
          duration: K.quick,
          height: 48,
          width: _open ? 196 : 48,
          padding: const EdgeInsets.only(left: 13),
          decoration: BoxDecoration(color: on ? K.amber : K.amber.withAlpha(0), borderRadius: BorderRadius.circular(12)),
          child: ClipRect(
            child: OverflowBox(
              minWidth: 0,
              maxWidth: 190,
              alignment: Alignment.centerLeft,
              child: Row(children: [
                IconTheme(data: IconThemeData(size: 22, color: ink), child: icon),
                const SizedBox(width: 18),
                AnimatedOpacity(
                  opacity: _open ? 1 : 0,
                  duration: K.quick,
                  child: Text(label,
                      style: K.label.copyWith(fontSize: 17, color: on ? K.ink : here ? K.amber : K.screen, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(int i, Widget icon, String label) {
    final here = i == widget.at, keys = _on == i && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final ink = keys ? K.ink : here ? K.amber : K.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: _press(
        i,
        label,
        AnimatedContainer(
          duration: K.quick,
          width: 76,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(color: keys ? K.amber : K.amber.withAlpha(0), borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            IconTheme(data: IconThemeData(size: 23, color: ink), child: icon),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, style: K.small.copyWith(fontSize: 12, color: ink)),
          ]),
        ),
      ),
    );
  }
}
