import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/tizen.dart';
import 'widgets.dart';

/// The opening animation over the app at launch: the stem of the "K" (brand/kinolet-mark.svg) grows
/// up, its two wings open out of it, it moves aside and the name comes out next to it, a glint runs
/// across, and the view flies through it into the app (already loading underneath).
/// Plays once per launch, 2 s; only the end with reduced motion.
///
/// A TV is busy building the main page just then and showed none of it smoothly (02.01). There it
/// waits on the dark screen until frames come in time, and what moves under it stands still.
class Splash extends StatefulWidget {
  const Splash({super.key});

  /// On screen on a TV: the app under it holds its own animations.
  static final covers = ValueNotifier(false);

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with TickerProviderStateMixin {
  static bool _played = false;
  late final AnimationController _c;
  bool _done = _played;

  @override
  void initState() {
    super.initState();
    _played = true;
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: _total));
    if (!_done) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final still = MediaQuery.of(context).disableAnimations;
        // A weak TV: the logo stands there while the app gets ready.
        if (still || Tizen.light) _c.value = 1700 / _total;
        if (still || !Orientation2.tv) return _play();
        Splash.covers.value = true;
        _wait = createTicker(_calm)..start();
      });
    }
  }

  void _play() => _c.forward().whenComplete(() {
        Splash.covers.value = false;
        if (mounted) setState(() => _done = true);
      });

  Ticker? _wait;
  Duration _last = Duration.zero;
  int _inTime = 0;

  /// Half a second at least, then ten frames in a row in time; three seconds at most.
  void _calm(Duration now) {
    _inTime = (now - _last).inMilliseconds < 40 ? _inTime + 1 : 0;
    _last = now;
    if (now.inMilliseconds < 3000 && (now.inMilliseconds < 500 || _inTime < 10)) return;
    _wait!.stop();
    _play();
  }

  @override
  void dispose() {
    _wait?.dispose();
    _c.dispose();
    Splash.covers.value = false;
    super.dispose();
  }

  static const _total = 2000; // ms

  /// How far along [a]..[b] (ms from the start) the animation is, 0 to 1.
  static double _in(double ms, double a, double b, [Curve c = Curves.linear]) =>
      c.transform(((ms - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value * _total;
          final exit = _in(t, 1700, 2000, Curves.easeInCubic);
          final scale = 1 + 9 * exit;
          final width = min(MediaQuery.sizeOf(context).width * 0.62, 480.0);
          return Container(
            color: AppColors.bg.withValues(alpha: 1 - _in(t, 1730, 2000, Curves.easeOut)),
            alignment: Alignment.center,
            child: Opacity(
              opacity: _in(t, 0, 130) * (1 - _in(t, 1760, 2000)),
              child: Transform.scale(
                scale: scale,
                child: CustomPaint(
                  size: Size(width, width * _LogoPainter.box.height / _LogoPainter.box.width),
                  painter: _LogoPainter(
                    stem: _in(t, 0, 380, Curves.easeOutCubic),
                    wings: _in(t, 260, 860),
                    slide: _in(t, 840, 1170, Curves.easeInOutCubic),
                    write: _in(t, 1170, 1480, Curves.easeInOut),
                    sheen: Orientation2.tv || t < 1400 || t > 1740 ? null : _in(t, 1400, 1740, Curves.easeInOut),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The mark (brand/kinolet-mark.svg), [size] high.
class KinoletMark extends StatelessWidget {
  const KinoletMark({super.key, this.size = 30});
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size * _Mark.box.width / _Mark.box.height, size), painter: const _MarkPainter());
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / _Mark.box.height);
    canvas.translate(-_Mark.box.left, -_Mark.box.top);
    _Mark.paint(canvas);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}

/// An SVG path of the commands the logo's files use: M, L, H, V, Q, C and Z, all absolute.
Path _svg(String d, [Path? into]) {
  final path = into ?? Path();
  var x = 0.0, y = 0.0;
  for (final m in RegExp(r'([MLHVQCZ])([^MLHVQCZ]*)').allMatches(d)) {
    final n = [for (final v in RegExp(r'-?[\d.]+').allMatches(m[2]!)) double.parse(v[0]!)];
    var i = 0;
    do {
      switch (m[1]!) {
        case 'M' when i == 0:
          path.moveTo(x = n[i++], y = n[i++]);
        case 'M' || 'L':
          path.lineTo(x = n[i++], y = n[i++]);
        case 'H':
          path.lineTo(x = n[i++], y);
        case 'V':
          path.lineTo(x, y = n[i++]);
        case 'Q':
          path.quadraticBezierTo(n[i++], n[i++], x = n[i++], y = n[i++]);
        case 'C':
          path.cubicTo(n[i++], n[i++], n[i++], n[i++], x = n[i++], y = n[i++]);
        case _:
          path.close();
      }
    } while (i < n.length);
  }
  return path;
}

/// The winged "K" in the units of brand/kinolet-mark.svg.
abstract final class _Mark {
  static const box = Rect.fromLTRB(32, 72, 285, 253);
  static const _joint = Offset(94, 191);
  static final _paint = Paint()..color = const Color(0xFFFF542F);

  static const _foot = 'L82 235 C79 246 70 253 57 253 Z', _head = 'M32 253 L57 118 C60 104 70 97 84 97 H111 L96 173';
  static const _high = 'C131 130 163 106 209 93 L285 72 C258 112 225 145 190 163 C155 181 120 182 94 191';
  static const _low = 'C127 185 159 187 181 204 C200 218 216 239 230 253 H174 C151 253 133 242 117 228 L89 205';
  static final _whole = _svg('$_head $_high $_low $_foot');
  static final _stem = _svg('$_head L94 191 L89 205 $_foot');
  static final _wings = [(_svg('M96 173 $_high Z'), 1.1), (_svg('M94 191 $_low Z'), -.7)];

  /// [stem]: how far it has grown; [wings]: how far they are open.
  static void paint(Canvas canvas, [double stem = 1, double wings = 1]) {
    if (stem == 1 && wings == 1) return canvas.drawPath(_whole, _paint);
    canvas.save();
    canvas.translate(0, box.bottom * (1 - stem));
    canvas.scale(1, stem);
    canvas.drawPath(_stem, _paint);
    canvas.restore();
    for (final (i, (path, folded)) in _wings.indexed) {
      final open = ((wings - i * .18) / .82).clamp(0.0, 1.0);
      if (open == 0) continue;
      final out = Curves.easeOutBack.transform(open);
      canvas.save();
      canvas.translate(_joint.dx, _joint.dy);
      canvas.rotate(folded * (1 - out));
      canvas.scale(out);
      canvas.translate(-_joint.dx, -_joint.dy);
      canvas.drawPath(path, _paint);
      canvas.restore();
    }
  }
}

/// The logo of brand/kinolet-logo.svg in its units: the mark and the name beside it.
class _LogoPainter extends CustomPainter {
  _LogoPainter({
    required this.stem,
    required this.wings,
    required this.slide,
    required this.write,
    required this.sheen,
  });
  final double stem, wings, slide, write;
  final double? sheen;

  static const box = Rect.fromLTRB(0, 0, 602, 170);

  /// Until the name comes the mark stands in the middle of [box], this much bigger.
  static const _alone = 1.5;
  static const _markMid = Offset(79.25, 86.25);

  /// "Кинолёт", a letter and its place each.
  static const _letters = [
    (0, 'M540 0 322 337 453 416 724 0ZM85 0V700H246V0ZM199 282V417H443V282ZM468 332 319 350 546 700H717Z'),
    (735, 'M75 0V538H230V218L492 538H635V0H480V320L219 0Z'),
    (1445, 'M75 0V538H230V328H464V538H620V0H464V201H230V0Z'),
    (2139, 'M327 -8Q241 -8 174.5 28.0Q108 64 69.5 126.5Q31 189 31 269Q31 350 69.5 412.5Q108 475 174.5 510.5Q241 546 327 546Q412 546 479.0 510.5Q546 475 584.0 413.0Q622 351 622 269Q622 189 584.0 126.5Q546 64 479.0 28.0Q412 -8 327 -8ZM327 120Q366 120 397.0 138.0Q428 156 446.0 189.5Q464 223 464 269Q464 316 446.0 349.0Q428 382 397.0 400.0Q366 418 327 418Q288 418 257.0 400.0Q226 382 207.5 349.0Q189 316 189 269Q189 223 207.5 189.5Q226 156 257.0 138.0Q288 120 327 120Z'),
    (2793, 'M88 -11Q70 -11 50.0 -8.0Q30 -5 7 1L15 129Q21 128 27.0 127.5Q33 127 38 127Q66 127 82.0 143.0Q98 159 106.0 186.5Q114 214 117.5 249.0Q121 284 123 322L131 538H591V0H435V448L470 410H234L267 450L260 315Q257 243 248.5 183.0Q240 123 221.0 79.5Q202 36 170.0 12.5Q138 -11 88 -11Z'),
    (3459, 'M338 -8Q246 -8 176.5 28.0Q107 64 69.0 126.5Q31 189 31 269Q31 350 68.5 412.5Q106 475 171.0 510.5Q236 546 318 546Q397 546 460.5 512.5Q524 479 561.0 416.5Q598 354 598 267Q598 258 597.0 246.5Q596 235 595 225H158V316H513L453 289Q453 331 436.0 362.0Q419 393 389.0 410.5Q359 428 319 428Q279 428 248.5 410.5Q218 393 201.0 361.5Q184 330 184 287V263Q184 219 203.5 185.5Q223 152 258.5 134.5Q294 117 342 117Q385 117 417.5 130.0Q450 143 477 169L560 79Q523 37 467.0 14.5Q411 -8 338 -8ZM416 612Q387 612 367.0 631.0Q347 650 347 681Q347 712 367.0 731.0Q387 750 416 750Q445 750 465.5 731.0Q486 712 486 681Q486 650 465.5 631.0Q445 612 416 612ZM214 612Q185 612 164.5 631.0Q144 650 144 681Q144 712 164.5 731.0Q185 750 214 750Q243 750 263.0 731.0Q283 712 283 681Q283 650 263.0 631.0Q243 612 214 612Z'),
    (4102, 'M190 0V446L225 410H8V538H527V410H310L345 446V0Z'),
  ];
  static final _name = () {
    final path = Path();
    for (final (x, d) in _letters) {
      path.addPath(_svg(d), Offset(x.toDouble(), 0));
    }
    return path;
  }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / box.width);
    final area = box.inflate(600);
    // Only the glint needs a layer of its own, and that is dear on a TV.
    if (sheen != null) canvas.saveLayer(area, Paint());

    canvas.save();
    final k = _alone + (1 - _alone) * slide;
    final at = Offset.lerp(box.center, _markMid, slide)!;
    canvas.translate(at.dx, at.dy);
    canvas.scale(k);
    canvas.translate(-_markMid.dx, 5 - _markMid.dy);
    canvas.scale(.5);
    _Mark.paint(canvas, stem, wings);
    canvas.restore();

    if (write > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(160, 0, 442 * write, 170));
      canvas.translate(163, 116);
      canvas.scale(.085, -.085);
      canvas.drawPath(_name, Paint()..color = Colors.white);
      canvas.restore();
    }
    final s = sheen;
    if (s != null) {
      // A band of light sweeping across, kept to the logo's own pixels.
      final x = box.left - 200 + (box.width + 400) * s;
      canvas.drawRect(
        area,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(
            Offset(x - 60, box.center.dy - 60),
            Offset(x + 60, box.center.dy + 60),
            [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0)],
            const [0, 0.5, 1],
          ),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter o) =>
      o.stem != stem || o.wings != wings || o.slide != slide || o.write != write || o.sheen != sheen;
}
