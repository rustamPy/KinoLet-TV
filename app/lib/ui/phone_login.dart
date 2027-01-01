import 'package:flutter/material.dart';

import '../core/phone_login.dart';
import '../core/qr.dart';
import 'player_look.dart';

/// The QR code beside the sign-in form of a TV ([form]). The page behind it is there only while
/// this is on the screen.
class PhoneLoginBeside extends StatefulWidget {
  const PhoneLoginBeside({super.key, required this.form, this.shown = true});
  final Widget form;

  /// Not for a new account. The form stays the same one then, and the remote where it was in it.
  final bool shown;

  /// Another one in tests.
  @visibleForTesting
  static Future<PhoneLogin?> Function() login = PhoneLogin.start;

  @override
  State<PhoneLoginBeside> createState() => _PhoneLoginBesideState();
}

class _PhoneLoginBesideState extends State<PhoneLoginBeside> {
  PhoneLogin? _login;
  Qr? _code;
  int _try = 0;

  /// The TV closes an app's connections while another one is on the screen: a new page then.
  late final _life = AppLifecycleListener(onResume: _open);

  @override
  void initState() {
    super.initState();
    _life;
    _open();
  }

  Future<void> _open() async {
    final now = ++_try;
    final l = await PhoneLoginBeside.login();
    if (!mounted || now != _try) {
      await l?.close();
      return;
    }
    final old = _login;
    setState(() {
      _login = l;
      _code = l == null ? null : Qr(l.address);
    });
    await old?.close();
  }

  @override
  void dispose() {
    _life.dispose();
    _login?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.shown ? _code : null;
    // No home network: the form alone, as before.
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (code != null) ...[
        SizedBox(
          width: 300,
          child: Column(children: [
            Semantics(
              label: 'QR-код для входа с телефона',
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                child: CustomPaint(painter: QrPainter(code)),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Войти с телефона', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text('Наведи камеру телефона на код и введи почту и пароль там. Телефон должен быть в той же сети Wi-Fi.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.secondary, fontSize: 14)),
          ]),
        ),
        const SizedBox(width: 48),
      ],
      Expanded(key: const ValueKey('form'), child: widget.form),
    ]);
  }
}

/// Dark on light with the light edge of four squares that cameras need.
class QrPainter extends CustomPainter {
  const QrPainter(this.code);
  final Qr code;

  @override
  void paint(Canvas canvas, Size size) {
    final one = size.shortestSide / (Qr.size + 8), ink = Paint()..color = Colors.black..isAntiAlias = false;
    for (var y = 0; y < Qr.size; y++) {
      for (var x = 0; x < Qr.size; x++) {
        // To the next square's edge: else thin light lines between them.
        if (code.dark(x, y)) canvas.drawRect(Rect.fromLTRB((x + 4) * one, (y + 4) * one, (x + 5) * one, (y + 5) * one), ink);
      }
    }
  }

  @override
  bool shouldRepaint(QrPainter old) => old.code != code;
}
