import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinolet/core/phone_login.dart';
import 'package:kinolet/core/qr.dart';
import 'package:kinolet/ui/phone_login.dart';

/// KINOLET_QR=folder: writes codes there as pictures, NN.png with the text in NN.txt, for a real reader.
/// KINOLET_PHONE=seconds: keeps a page up for a real browser; its address goes to KINOLET_QR/address.txt.
final _out = Platform.environment['KINOLET_QR'], _phone = int.tryParse(Platform.environment['KINOLET_PHONE'] ?? '');

Future<(int, String)> _send(Uri to, String method, [String? body]) async {
  final c = HttpClient();
  final q = await c.openUrl(method, to);
  if (body != null) q.write(body);
  final a = await q.close(), text = await utf8.decodeStream(a);
  c.close();
  return (a.statusCode, text);
}

void main() {
  final key = [for (var i = 0; i < 16; i++) i * 7];

  test('a code holds an address; a longer text is refused', () {
    final q = Qr('http://192.168.100.100:54321/#AAAAAAAAAAAAAAAAAAAAAA');
    for (final (x, y) in [(0, 0), (26, 0), (0, 26)]) {
      expect([for (var i = 0; i < 7; i++) q.dark(x + i, y)], everyElement(isTrue));
      expect(q.dark(x + 1, y + 1), isFalse);
    }
    expect(() => Qr('x' * 63), throwsArgumentError);
  });

  // Made by the phone page's own script, with this key.
  const sealed = 'mv271XXYD1YhunzWsLOgBnDY5FUn+SAiyitJ1kWe3rkWKW8KlEkcwp0IfA86PV192nmHn1taKqPZ9028TGfZl8NOcAAmVrK/GenVjl9ifsbQuntnSFIiLzV2gb1NAbehBDKedf2z+eTr7TBpllg0A72bRm473oRyI8nRW8YNBVg1N0Qh+abk6DePwrG6YSuQILdMbdyOP0dA/E7aKU+ju88LCPHRumCGHYj3';
  test('opens what the phone page sealed, and nothing changed or made with another key', () {
    final letter = base64.decode(sealed);
    final who = PhoneLogin.unseal(key, letter)!;
    expect((who.email, who.password), ('anna@example.test', 'Пароль "1" & длинный, длиннее тридцати двух байт 🙂'));
    for (final i in [0, 20, 50, letter.length - 1]) {
      expect(PhoneLogin.unseal(key, [...letter]..[i] ^= 1), isNull);
    }
    expect(PhoneLogin.unseal([...key]..[3] ^= 1, letter), isNull);
    expect(PhoneLogin.unseal(key, letter.sublist(0, 30)), isNull);
  });

  test('the page is served; letters not from the code never reach the sign-in', () async {
    final asked = <String>[];
    final l = (await PhoneLogin.start(at: InternetAddress.loopbackIPv4, signIn: (e, p) async {
      asked.add(e);
      return null;
    }))!;
    final u = Uri.parse(l.address);
    expect(u.fragment, hasLength(22));
    expect(l.address.length, lessThanOrEqualTo(Qr.most));
    final (ok, page) = await _send(u.removeFragment(), 'GET');
    expect(ok, 200);
    expect(page, isNot(contains(u.fragment)), reason: 'the key is in the picture only');
    for (final bad in ['', 'x', sealed, base64.encode(List.filled(100, 1)), 'A' * 9000]) {
      final (_, said) = await _send(u.removeFragment().replace(path: '/in'), 'POST', bad);
      expect((jsonDecode(said) as Map)['error'], isNotNull);
    }
    expect((await _send(u.removeFragment().replace(path: '/else'), 'GET')).$1, 404);
    expect(asked, isEmpty);
    await l.close();
    await expectLater(_send(u.removeFragment(), 'GET'), throwsA(isA<SocketException>()));
  });

  test('codes for a real reader', () async {
    for (final (i, t) in ['http://10.0.0.2:8/#abcdefghijklmnopqrstuv', 'http://192.168.100.100:54321/#-_Zz09AAAAbbbbCCCCdddd', 'http://172.16.5.77:40404/#Qwertyuiopasdfghjklzxc', 'x' * 62].indexed) {
      final r = ui.PictureRecorder(), c = Canvas(r)..drawColor(Colors.white, BlendMode.src);
      QrPainter(Qr(t)).paint(c, const Size(410, 410));
      final png = await (await r.endRecording().toImage(410, 410)).toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$i.png').writeAsBytesSync(png!.buffer.asUint8List());
      File('$_out/$i.txt').writeAsStringSync(t);
    }
  }, skip: _out == null);

  test('a page for a real browser', () async {
    final l = (await PhoneLogin.start(at: InternetAddress.loopbackIPv4, signIn: (e, p) async {
      File('$_out/asked.txt').writeAsStringSync('$e|$p\n', mode: FileMode.append);
      return p == 'верный пароль' ? null : 'Неверная почта или пароль';
    }))!;
    File('$_out/address.txt').writeAsStringSync(l.address);
    await Future<void>.delayed(Duration(seconds: _phone!));
    await l.close();
  }, skip: _phone == null, timeout: const Timeout(Duration(minutes: 10)));
}
