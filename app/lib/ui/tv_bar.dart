import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import 'player_look.dart';

/// How far one press of an arrow jumps: a few presses in a row (or the arrow held) go further each.
int tvStep(int inARow) => switch (inARow) {
      < 4 => 10,
      < 10 => 30,
      < 20 => 60,
      _ => 180,
    };

/// A button of the player's bar on a TV.
class TvBarButton {
  const TvBarButton(this.icon, this.label, this.press);
  final IconData icon;
  final String label;
  final VoidCallback press;
}

/// One choice of a selection bar.
typedef TvChoice = ({String label, bool on, VoidCallback pick});

/// A small window in the middle of the screen: ▲ ▼ between the choices, OK takes one, Back closes.
Future<void> showTvPicker(
  BuildContext context, {
  required String title,
  required List<TvChoice> choices,
  required String none,
}) {
  final now = choices.indexWhere((c) => c.on);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: const Color(0x99000000),
    transitionDuration: const Duration(milliseconds: 180),
    transitionBuilder: (_, a, _, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(opacity: t, child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(t), child: child));
    },
    pageBuilder: (c, _, _) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 420, maxHeight: MediaQuery.sizeOf(c).height * .72),
        child: Material(
          color: const Color(0xF51A1A1D),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: const BorderSide(color: Colors.white12)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              if (choices.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(none, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final (i, x) in choices.indexed)
                        _Choice(
                          x,
                          autofocus: i == (now < 0 ? 0 : now),
                          pick: () {
                            Navigator.pop(c);
                            x.pick();
                          },
                        ),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ),
    ),
  );
}

class _Choice extends StatefulWidget {
  const _Choice(this.choice, {required this.autofocus, required this.pick});
  final TvChoice choice;
  final bool autofocus;
  final VoidCallback pick;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  bool _here = false, _byMouse = false;
  final _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        focusNode: _node,
        autofocus: widget.autofocus,
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        // A computer's pointer picks as the remote does.
        onHover: (on) {
          _byMouse = on;
          if (on) _node.requestFocus();
        },
        borderRadius: BorderRadius.circular(16),
        onFocusChange: (on) {
          setState(() => _here = on);
          // Not under the pointer: the list would run away from it.
          if (on && !_byMouse) Scrollable.ensureVisible(context, alignment: .5, duration: const Duration(milliseconds: 150));
        },
        onTap: widget.pick,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(color: _here ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Expanded(
              child: Text(widget.choice.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _here ? Colors.black : Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            if (widget.choice.on) ...[
              const SizedBox(width: 10),
              const Icon(CupertinoIcons.checkmark, size: 18, color: AppColors.accent),
            ],
          ]),
        ),
      ),
    );
  }
}

/// The player's bar on a Samsung TV: the title, the film's line with the place a jump leads to, and
/// buttons under it. It only draws; the player screen takes the keys.
class TvBar extends StatelessWidget {
  const TvBar({
    super.key,
    required this.title,
    this.subtitle = '',
    required this.position,
    required this.duration,
    this.buffered = Duration.zero,
    this.target,
    required this.playing,
    required this.buttons,
    this.selected,
  });
  final String title, subtitle;
  final Duration position, duration, buffered;

  /// Where the arrows lead, while a jump is being picked or carried out.
  final Duration? target;
  final bool playing;
  final List<TvBarButton> buttons;

  /// The button the remote is on; null: the arrows jump.
  final int? selected;

  static String time(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    String two(int n) => '$n'.padLeft(2, '0');
    return s >= 3600 ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final at = target ?? position;
    double part(Duration d) => duration > Duration.zero ? (d.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0) : 0;
    final jump = target == null ? 0 : (target! - position).inSeconds;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x99000000), Colors.transparent, Colors.transparent, Color(0xE6000000)],
          stops: [0, .25, .5, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(48, 32, 48, 30),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
          if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 15)),
          const Spacer(),
          if (jump != 0)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(jump < 0 ? CupertinoIcons.backward_fill : CupertinoIcons.forward_fill, color: AppColors.accent, size: 24),
                  const SizedBox(width: 10),
                  Text(time(at), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 10),
                  Text('${jump < 0 ? '−' : '+'}${time(Duration(seconds: jump.abs()))}',
                      style: const TextStyle(color: Colors.white70, fontSize: 17)),
                ]),
              ),
            ),
          Row(children: [
            Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            SizedBox(width: 66, child: Text(time(at), style: const TextStyle(color: Colors.white, fontSize: 16))),
            Expanded(
              child: SizedBox(
                height: 18,
                child: CustomPaint(painter: _Line(part(at), part(buffered), target == null ? null : part(position), selected == null)),
              ),
            ),
            SizedBox(
              width: 78,
              child: Text('−${time(duration - at)}',
                  textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 16)),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              // A series has more of them: all a little smaller rather than cut short.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(children: [
                  for (final (i, b) in buttons.indexed) _button(b, i == selected),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            Text(selected == null ? '◀ ▶ перемотка   ▼ кнопки' : '◀ ▶ выбор   ▲ к фильму',
                style: const TextStyle(color: Colors.white54, fontSize: 13)),
          ]),
        ]),
      ),
    );
  }
}

/// The same bar on a computer, for a mouse: the line is dragged, the buttons are clicked and light up
/// under the pointer. [more] (the volume, full screen) stands at the right end.
class DeskBar extends StatefulWidget {
  const DeskBar({
    super.key,
    required this.position,
    required this.duration,
    this.buffered = Duration.zero,
    required this.playing,
    required this.onPlay,
    required this.onSeek,
    required this.buttons,
    this.more = const [],
  });
  final Duration position, duration, buffered;
  final bool playing;
  final VoidCallback onPlay;
  final Future<void> Function(Duration to) onSeek;
  final List<TvBarButton> buttons;
  final List<Widget> more;

  static const height = 132.0;

  @override
  State<DeskBar> createState() => _DeskBarState();
}

class _DeskBarState extends State<DeskBar> {
  /// Where the line is being dragged to, and until the film is there.
  Duration? _target;
  bool _over = false;

  void _drag(double x, double width) {
    if (widget.duration <= Duration.zero || width <= 0) return;
    setState(() => _target = widget.duration * (x / width).clamp(0.0, 1.0));
  }

  Future<void> _drop() async {
    final to = _target;
    if (to == null) return;
    await widget.onSeek(to);
    // The film still tells its old place for a moment: the line would jump back and forth.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (mounted && _target == to) setState(() => _target = null);
  }

  @override
  Widget build(BuildContext context) {
    final at = _target ?? widget.position, all = widget.duration;
    double part(Duration d) => all > Duration.zero ? (d.inMilliseconds / all.inMilliseconds).clamp(0.0, 1.0) : 0;
    return Container(
      height: DeskBar.height,
      padding: const EdgeInsets.fromLTRB(28, 0, 20, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xB3000000)]),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
        Row(children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPlay,
              child: SizedBox(
                width: 32,
                height: 32,
                child: Icon(widget.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: Colors.white, size: 20),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(width: 66, child: Text(TvBar.time(at), style: const TextStyle(color: Colors.white, fontSize: 16))),
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) => MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _over = true),
                onExit: (_) => setState(() => _over = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (e) => _drag(e.localPosition.dx, box.maxWidth),
                  onTapUp: (_) => _drop(),
                  onHorizontalDragStart: (e) => _drag(e.localPosition.dx, box.maxWidth),
                  onHorizontalDragUpdate: (e) => _drag(e.localPosition.dx, box.maxWidth),
                  onHorizontalDragEnd: (_) => _drop(),
                  child: SizedBox(
                    height: 32,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _Line(part(at), part(widget.buffered), _target == null ? null : part(widget.position), _over || _target != null),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 82,
            child: Text('−${TvBar.time(all - at)}',
                textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 16)),
          ),
          const SizedBox(width: 8),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 48,
          child: Row(children: [
            Expanded(
              child: LayoutBuilder(
                builder: (_, box) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(children: [
                    // A narrow window: the signs alone, rather than words too small to read.
                    for (final b in widget.buttons) _DeskButton(b, words: box.maxWidth > widget.buttons.length * 80),
                  ]),
                ),
              ),
            ),
            ...widget.more,
          ]),
        ),
      ]),
    );
  }
}

class _DeskButton extends StatefulWidget {
  const _DeskButton(this.button, {required this.words});
  final TvBarButton button;
  final bool words;

  @override
  State<_DeskButton> createState() => _DeskButtonState();
}

class _DeskButtonState extends State<_DeskButton> {
  bool _over = false;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: widget.words ? '' : widget.button.label,
        child: Semantics(
          button: true,
          label: widget.button.label,
          excludeSemantics: true,
          onTap: widget.button.press,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _over = true),
            onExit: (_) => setState(() => _over = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.button.press,
              child: _button(widget.button, _over, words: widget.words),
            ),
          ),
        ),
      );
}

Widget _button(TvBarButton b, bool on, {bool words = true}) => Container(
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(color: on ? Colors.white : Colors.white12, borderRadius: BorderRadius.circular(22)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(b.icon, size: 18, color: on ? Colors.black : Colors.white),
        if (words) ...[
          const SizedBox(width: 8),
          Text(b.label,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? Colors.black : Colors.white)),
        ],
      ]),
    );

class _Line extends CustomPainter {
  const _Line(this.at, this.held, this.was, this.active);
  final double at, held;
  final double? was;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2, h = active ? 6.0 : 4.0;
    void bar(double to, Color c) => canvas.drawRRect(
        RRect.fromLTRBR(0, y - h / 2, size.width * to, y + h / 2, Radius.circular(h / 2)), Paint()..color = c);
    bar(1, Colors.white24);
    if (held > 0) bar(held, Colors.white38);
    bar(at, AppColors.accent);
    final w = was;
    if (w != null) canvas.drawRect(Rect.fromCenter(center: Offset(size.width * w, y), width: 3, height: 14), Paint()..color = Colors.white70);
    canvas.drawCircle(Offset(size.width * at, y), active ? 8 : 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Line o) => o.at != at || o.held != held || o.was != was || o.active != active;
}
