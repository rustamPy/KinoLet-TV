import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'account.dart';
import 'cast.dart';
import 'diag.dart';

/// Signing in on a TV from a phone: the TV shows a QR code with the address of a small page it keeps
/// itself while the sign-in screen is open; what is typed there comes back to the TV.
///
/// The home network carries plain http, so the e-mail and password come sealed with a key that is
/// only in the picture: it stands after the "#", which a browser never sends.
class PhoneLogin {
  PhoneLogin._(this._server, String host, this._key, this._signIn)
      : address = 'http://$host:${_server.port}/#${base64Url.encode(_key).replaceAll('=', '')}';

  final HttpServer _server;
  final List<int> _key;
  final Future<String?> Function(String email, String password) _signIn;
  final _used = <String>{};
  bool _busy = false;

  /// For the QR code.
  final String address;

  static const _limit = 4096;

  /// Null when the TV is in no home network. [signIn] gives null when signed in, else what to say.
  static Future<PhoneLogin?> start({Future<String?> Function(String, String)? signIn, InternetAddress? at}) async {
    try {
      final own = at ?? (await CastFinder.ownAddresses()).firstOrNull ?? await _outward();
      if (own == null) {
        Diag.log('phone-login', 'no-network');
        return null;
      }
      final r = Random.secure();
      final s = PhoneLogin._(await HttpServer.bind(own, 0), own.address, [for (var i = 0; i < 16; i++) r.nextInt(256)], signIn ?? _account);
      s._server.listen((q) => unawaited(s._handle(q)), onError: (Object _) {});
      Diag.log('phone-login', 'open');
      return s;
    } catch (e) {
      Diag.log('phone-login', 'failed', {'error': '$e'});
      return null;
    }
  }

  /// A TV may not list its networks: the address it goes out by, then.
  static Future<InternetAddress?> _outward() async {
    try {
      final s = await Socket.connect(Uri.parse(Supabase.url).host, 443, timeout: const Duration(seconds: 5));
      final a = s.address;
      s.destroy();
      return a.type == InternetAddressType.IPv4 && CastFinder.isHome(a.address) ? a : null;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _account(String email, String password) async {
    final a = Account.shared;
    if (await a.signIn(email, password)) return null;
    if (a.pendingEmail != null) return 'Почта ещё не подтверждена. Введи на телевизоре код из письма';
    return a.error ?? 'Не получилось войти';
  }

  Future<void> close() => _server.close(force: true);

  static List<int> _mac(List<int> key, List<int> data) => Hmac(sha256, key).convert(data).bytes;

  /// The e-mail and password from a sealed letter: 16 bytes used once, 32 of proof, the text under
  /// a stream of HMACs. Null: not made with this key, or changed on the way.
  static ({String email, String password})? unseal(List<int> key, List<int> letter) {
    if (letter.length < 49) return null;
    final once = letter.sublist(0, 16), proof = letter.sublist(16, 48), text = letter.sublist(48);
    final real = _mac(_mac(key, utf8.encode('proof')), [...once, ...text]), cover = _mac(key, utf8.encode('cover'));
    var differ = 0;
    for (var i = 0; i < 32; i++) {
      differ |= real[i] ^ proof[i];
    }
    if (differ != 0) return null;
    for (var i = 0; i < text.length; i += 32) {
      final k = _mac(cover, [...once, i ~/ 32]);
      for (var j = i; j < text.length && j < i + 32; j++) {
        text[j] ^= k[j - i];
      }
    }
    try {
      final j = jsonDecode(utf8.decode(text)) as Map;
      return (email: '${j['e']}', password: '${j['p']}');
    } catch (_) {
      return null;
    }
  }

  Future<void> _handle(HttpRequest q) async {
    final a = q.response;
    try {
      a.headers
        ..set('Cache-Control', 'no-store')
        ..set('X-Content-Type-Options', 'nosniff')
        ..set('Referrer-Policy', 'no-referrer')
        ..set('Content-Security-Policy',
            "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; form-action 'none'");
      if (q.method == 'GET' && q.uri.path == '/') {
        a.headers.contentType = ContentType.html;
        a.write(_page);
      } else if (q.method == 'POST' && q.uri.path == '/in') {
        a.headers.contentType = ContentType.json;
        a.write(jsonEncode(await _letter(q)));
      } else {
        a.statusCode = HttpStatus.notFound;
      }
      await a.close();
    } catch (_) {
      // The phone went away.
    }
  }

  Future<Map<String, Object?>> _letter(HttpRequest q) async {
    const old = 'Этот код уже не действует. Отсканируй его на телевизоре ещё раз';
    final body = <int>[];
    await for (final part in q.timeout(const Duration(seconds: 10))) {
      body.addAll(part);
      if (body.length > _limit) return {'error': old};
    }
    final List<int> letter;
    try {
      letter = base64.decode(ascii.decode(body));
    } catch (_) {
      return {'error': old};
    }
    final who = unseal(_key, letter);
    // The same letter twice is someone else's copy of it.
    if (who == null || !_used.add(base64.encode(letter.sublist(0, 16)))) return {'error': old};
    if (_busy) return {'error': 'Телевизор уже входит, подожди немного'};
    _busy = true;
    try {
      final error = await _signIn(who.email.trim(), who.password);
      Diag.log('phone-login', error == null ? 'in' : 'refused');
      return {'error': error};
    } finally {
      _busy = false;
    }
  }

  // SHA-256 by hand: a browser gives its own (crypto.subtle) to https pages only.
  static const _page = r'''<!DOCTYPE html>
<html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Вход на телевизоре</title><style>
*{box-sizing:border-box}body{margin:0;min-height:100vh;background:#08090c;color:#f4efe6;font:17px/1.45 -apple-system,Roboto,"Segoe UI",sans-serif;padding:40px 22px}
main{max-width:400px;margin:0 auto}h1{font-size:27px;line-height:1.2;margin:0 0 8px}p{color:#a5a9b4;margin:0 0 24px}
label{display:block;margin:0 0 16px;color:#a5a9b4;font-size:15px}input{display:block;width:100%;margin-top:6px;padding:14px;font-size:17px;color:#f4efe6;background:#15171d;border:1px solid #333845;border-radius:12px}
input:focus{outline:2px solid #f5b041;border-color:transparent}button{width:100%;padding:15px;font-size:18px;font-weight:700;color:#14100a;background:#f5b041;border:0;border-radius:12px}
button:disabled{opacity:.55}#say{min-height:26px;margin:16px 0 0;color:#ff8a80}#done{display:none}.ok #form{display:none}.ok #done{display:block}
</style></head><body><main>
<div id="form"><h1>Вход на телевизоре</h1><p>Введи почту и пароль от своего аккаунта. Телевизор войдёт сам.</p>
<form><label>Почта<input id="e" type="email" autocomplete="username" autocapitalize="none" autocorrect="off" spellcheck="false" required></label>
<label>Пароль<input id="p" type="password" autocomplete="current-password" required></label>
<button id="go">Войти</button></form><div id="say" role="alert"></div></div>
<div id="done" role="status"><h1>Готово</h1><p>Телевизор вошёл в аккаунт. Эту страницу можно закрыть.</p></div>
</main><script>
'use strict';
const $=i=>document.getElementById(i),utf=s=>[...new TextEncoder().encode(s)];
const K=[],H0=[];(()=>{const f=x=>(x-Math.floor(x))*4294967296|0;for(let n=2;K.length<64;n++){let p=1;for(let d=2;d*d<=n;d++)if(n%d==0){p=0;break}if(p){if(H0.length<8)H0.push(f(Math.sqrt(n)));K.push(f(Math.cbrt(n)))}}})();
function sha(m){const l=m.length,b=m.concat(128);while(b.length%64!=56)b.push(0);for(let i=7;i>=0;i--)b.push(Math.floor(l*8/2**(8*i))&255);
const h=H0.slice(),r=(x,n)=>x>>>n|x<<32-n;for(let o=0;o<b.length;o+=64){const w=[];for(let i=0;i<64;i++){if(i<16){const q=o+i*4;w[i]=b[q]<<24|b[q+1]<<16|b[q+2]<<8|b[q+3]}else{const x=w[i-15],y=w[i-2];w[i]=w[i-16]+(r(x,7)^r(x,18)^x>>>3)+w[i-7]+(r(y,17)^r(y,19)^y>>>10)|0}}
let[a,B,c,d,e,f,g,z]=h;for(let i=0;i<64;i++){const t=z+(r(e,6)^r(e,11)^r(e,25))+(e&f^~e&g)+K[i]+w[i]|0,u=(r(a,2)^r(a,13)^r(a,22))+(a&B^a&c^B&c)|0;z=g;g=f;f=e;e=d+t|0;d=c;c=B;B=a;a=t+u|0}
[a,B,c,d,e,f,g,z].forEach((v,i)=>h[i]=h[i]+v|0)}return h.flatMap(v=>[v>>>24,v>>>16&255,v>>>8&255,v&255])}
function mac(k,m){const p=k.concat(Array(64-k.length).fill(0));return sha(p.map(x=>x^92).concat(sha(p.map(x=>x^54).concat(m))))}
function seal(k,s){const n=[...crypto.getRandomValues(new Uint8Array(16))],t=utf(s),c=mac(k,utf('cover'));
for(let i=0;i<t.length;i+=32){const q=mac(c,n.concat(i/32));for(let j=i;j<t.length&&j<i+32;j++)t[j]^=q[j-i]}
return btoa(String.fromCharCode(...n,...mac(mac(k,utf('proof')),n.concat(t)),...t))}
let key=[];try{key=[...atob(location.hash.slice(1).replace(/-/g,'+').replace(/_/g,'/'))].map(c=>c.charCodeAt(0))}catch(_){}
if(key.length!=16){$('say').textContent='Отсканируй код на телевизоре ещё раз';$('go').disabled=true}
document.querySelector('form').onsubmit=async v=>{v.preventDefault();const g=$('go'),s=$('say');g.disabled=true;g.textContent='Секунду…';s.textContent='';
try{const r=await fetch('/in',{method:'POST',body:seal(key,JSON.stringify({e:$('e').value,p:$('p').value}))}),j=await r.json();
if(j.error)s.textContent=j.error;else{$('p').value='';document.body.className='ok'}}
catch(_){s.textContent='Телевизор не отвечает. Проверь, что телефон в той же сети Wi-Fi и на телевизоре открыт экран входа'}
g.disabled=false;g.textContent='Войти'};
</script></body></html>''';
}
