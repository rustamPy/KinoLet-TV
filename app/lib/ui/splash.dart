import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// The opening animation over the app at launch: the frames of a film strip drop into a column, a
/// paper plane flies up to them, and together they are the "K" of brand/kinolet-mark.svg. It moves
/// aside, the name is written next to it, a glint runs across, and the view flies through it into
/// the app (already loading underneath).
/// Plays once per launch, 2 s; only the end with reduced motion.
class Splash extends StatefulWidget {
  const Splash({super.key});

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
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
        if (MediaQuery.of(context).disableAnimations) _c.value = 1700 / _total;
        _c.forward().whenComplete(() {
          if (mounted) setState(() => _done = true);
        });
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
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
          final width = min(MediaQuery.sizeOf(context).width * 0.62, 380.0);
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
                    frames: _in(t, 0, 520),
                    flight: _in(t, 260, 860, Curves.easeOutCubic),
                    slide: _in(t, 840, 1170, Curves.easeInOutCubic),
                    write: _in(t, 1170, 1480, Curves.easeInOut),
                    sheen: t < 1400 || t > 1740 ? null : _in(t, 1400, 1740, Curves.easeInOut),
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
  const KinoletMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size(size * _Mark.size.width / _Mark.size.height, size), painter: const _MarkPainter());
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / _Mark.size.height);
    _Mark.strip(canvas);
    _Mark.plane(canvas);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}

/// The "K" in the units of brand/kinolet-mark.svg: four frames of film and a paper plane.
abstract final class _Mark {
  static const size = Size(560, 600);
  static const _light = Color(0xFFFFE3A6), _mid = Color(0xFFF0902E), _dark = Color(0xFFB5501C);
  static final _top = Path()..addPolygon(const [Offset(186, 289), Offset(542, 18), Offset(388, 289)], true);
  static final _low = Path()..addPolygon(const [Offset(186, 311), Offset(388, 311), Offset(542, 582)], true);

  /// [t]: the frames fall into place one after another, 1 when all stand.
  static void strip(Canvas canvas, [double t = 1]) {
    for (var i = 0; i < 4; i++) {
      // The lowest first.
      final own = Curves.easeOutBack.transform((t * 2 - (3 - i) / 3).clamp(0.0, 1.0));
      if (own <= 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, i * 156 - 260 * (1 - own), 132, 132), const Radius.circular(30)),
        Paint()..color = K.screen.withValues(alpha: own.clamp(0.0, 1.0)),
      );
    }
  }

  static void plane(Canvas canvas) {
    for (final (path, to, colors) in [
      (_top, const Offset(542, 18), const [_mid, _light]),
      (_low, const Offset(542, 582), const [_dark, _mid]),
    ]) {
      final paint = Paint()..shader = ui.Gradient.linear(const Offset(186, 300), to, colors);
      canvas.drawPath(path, paint);
      canvas.drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 36
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }
}

/// The logo of brand/kinolet-logo.svg: the mark and the name beside it.
class _LogoPainter extends CustomPainter {
  _LogoPainter({
    required this.frames,
    required this.flight,
    required this.slide,
    required this.write,
    required this.sheen,
  });
  final double frames, flight, slide, write;
  final double? sheen;

  static const box = Rect.fromLTRB(0, 0, 1149, 300);

  /// Until the name comes the mark stands in the middle of [box], this much bigger.
  static const _alone = 1.35;

  static final _name = TextPainter(
    text: TextSpan(text: 'Kinolet', style: K.hero.copyWith(fontSize: 300, height: 1, letterSpacing: 3)),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / box.width);
    final area = box.inflate(1200);
    canvas.saveLayer(area, Paint());

    canvas.save();
    final k = _alone + (1 - _alone) * slide;
    canvas.translate((box.width / 2 - 140 * k) * (1 - slide), 150 * (1 - k));
    canvas.scale(k * .5);
    _Mark.strip(canvas, frames);
    if (flight > 0) {
      // In from the right on a curve, turning level as it arrives.
      final left = 1 - flight;
      canvas.save();
      canvas.translate(186 + 1500 * left, 300 - 520 * sin(pi * left * .8));
      canvas.rotate(-.7 * left);
      canvas.translate(-186, -300);
      _Mark.plane(canvas);
      canvas.restore();
    }
    canvas.restore();

    if (write > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(300, -100, 860 * write, 500));
      _name.paint(canvas, Offset(314, 252 - _name.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
      canvas.restore();
    }
    final s = sheen;
    if (s != null) {
      // A band of light sweeping across, kept to the logo's own pixels.
      final x = box.left - 400 + (box.width + 800) * s;
      canvas.drawRect(
        area,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(
            Offset(x - 120, box.center.dy - 120),
            Offset(x + 120, box.center.dy + 120),
            [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0)],
            const [0, 0.5, 1],
          ),
      );
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter o) =>
      o.frames != frames || o.flight != flight || o.slide != slide || o.write != write || o.sheen != sheen;
}
