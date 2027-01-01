import 'dart:convert';
import 'dart:typed_data';

/// A QR code (ISO 18004) of one size, enough for a home-network address with a key: version 4,
/// 33 × 33, error correction M, up to 62 bytes.
class Qr {
  Qr._(this._dark);
  static const size = 33, most = 62;
  static const _data = 32, _ecc = 18; // in each of the two blocks
  final Uint8List _dark;

  bool dark(int x, int y) => _dark[y * size + x] == 1;

  factory Qr(String text) {
    final bytes = utf8.encode(text);
    if (bytes.length > most) throw ArgumentError.value(text.length, 'text', 'too long for this code');
    final words = _words(bytes);
    Uint8List? best;
    var least = 1 << 30;
    for (var mask = 0; mask < 8; mask++) {
      final d = _draw(words, mask), p = _penalty(d);
      if (p < least) (best, least) = (d, p);
    }
    return Qr._(best!);
  }

  /// Byte mode, the length, the text, the filling; then each block's correction, all interleaved.
  static List<int> _words(List<int> text) {
    final bits = <int>[];
    void put(int v, int n) {
      for (var i = n - 1; i >= 0; i--) {
        bits.add(v >> i & 1);
      }
    }

    put(4, 4);
    put(text.length, 8);
    for (final b in text) {
      put(b, 8);
    }
    for (var i = 0; i < 4 && bits.length < _data * 2 * 8; i++) {
      bits.add(0);
    }
    while (bits.length % 8 != 0) {
      bits.add(0);
    }
    for (var i = 0; bits.length < _data * 2 * 8; i++) {
      put(i.isEven ? 0xEC : 0x11, 8);
    }
    final all = [for (var i = 0; i < bits.length; i += 8) bits.skip(i).take(8).fold(0, (a, b) => a << 1 | b)];
    final blocks = [all.sublist(0, _data), all.sublist(_data)], ecc = [for (final b in blocks) _correct(b)];
    return [
      for (var i = 0; i < _data; i++) ...[blocks[0][i], blocks[1][i]],
      for (var i = 0; i < _ecc; i++) ...[ecc[0][i], ecc[1][i]],
    ];
  }

  static int _mul(int a, int b) {
    var r = 0;
    for (var i = 7; i >= 0; i--) {
      r = r << 1 ^ (r >> 7) * 0x11D;
      if (b >> i & 1 == 1) r ^= a;
    }
    return r;
  }

  /// Reed-Solomon.
  static List<int> _correct(List<int> data) {
    final by = List.filled(_ecc, 0)..[_ecc - 1] = 1;
    for (var i = 0, root = 1; i < _ecc; i++, root = _mul(root, 2)) {
      for (var j = 0; j < _ecc; j++) {
        by[j] = _mul(by[j], root) ^ (j + 1 < _ecc ? by[j + 1] : 0);
      }
    }
    final left = List.filled(_ecc, 0, growable: true);
    for (final b in data) {
      final f = b ^ left.removeAt(0);
      left.add(0);
      for (var i = 0; i < _ecc; i++) {
        left[i] ^= _mul(by[i], f);
      }
    }
    return left;
  }

  static Uint8List _draw(List<int> words, int mask) {
    final d = Uint8List(size * size), fixed = Uint8List(size * size);
    void set(int x, int y, bool on) {
      d[y * size + x] = on ? 1 : 0;
      fixed[y * size + x] = 1;
    }

    for (var i = 0; i < size; i++) {
      set(6, i, i.isEven);
      set(i, 6, i.isEven);
    }
    for (final (cx, cy) in [(3, 3), (size - 4, 3), (3, size - 4)]) {
      for (var y = -4; y <= 4; y++) {
        for (var x = -4; x <= 4; x++) {
          final px = cx + x, py = cy + y, far = x.abs() > y.abs() ? x.abs() : y.abs();
          if (px >= 0 && py >= 0 && px < size && py < size) set(px, py, far != 2 && far != 4);
        }
      }
    }
    for (var y = -2; y <= 2; y++) {
      for (var x = -2; x <= 2; x++) {
        set(26 + x, 26 + y, (x.abs() > y.abs() ? x.abs() : y.abs()) != 1);
      }
    }
    // The correction level (M: 00) and the mask, twice.
    var rest = mask;
    for (var i = 0; i < 10; i++) {
      rest = rest << 1 ^ (rest >> 9) * 0x537;
    }
    final format = (mask << 10 | rest) ^ 0x5412;
    bool bit(int i) => format >> i & 1 == 1;
    for (var i = 0; i < 6; i++) {
      set(8, i, bit(i));
    }
    set(8, 7, bit(6));
    set(8, 8, bit(7));
    set(7, 8, bit(8));
    for (var i = 9; i < 15; i++) {
      set(14 - i, 8, bit(i));
    }
    for (var i = 0; i < 8; i++) {
      set(size - 1 - i, 8, bit(i));
    }
    for (var i = 8; i < 15; i++) {
      set(8, size - 15 + i, bit(i));
    }
    set(8, size - 8, true);
    // The words, up and down in pairs of columns from the right; the few left over stay light.
    var n = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var v = 0; v < size; v++) {
        for (var j = 0; j < 2; j++) {
          final x = right - j, y = (right + 1) & 2 == 0 ? size - 1 - v : v;
          if (fixed[y * size + x] == 1) continue;
          final on = n < words.length * 8 && words[n >> 3] >> (7 - (n & 7)) & 1 == 1;
          n++;
          final flip = switch (mask) {
            0 => (x + y) % 2,
            1 => y % 2,
            2 => x % 3,
            3 => (x + y) % 3,
            4 => (x ~/ 3 + y ~/ 2) % 2,
            5 => x * y % 2 + x * y % 3,
            6 => (x * y % 2 + x * y % 3) % 2,
            _ => ((x + y) % 2 + x * y % 3) % 2,
          } ==
              0;
          d[y * size + x] = on != flip ? 1 : 0;
        }
      }
    }
    return d;
  }

  /// How hard it is to read: long runs, blocks of one colour, likenesses of the corners, the balance.
  static int _penalty(Uint8List d) {
    var p = 0, dark = 0;
    for (final across in [true, false]) {
      int at(int a, int b) => across ? d[a * size + b] : d[b * size + a];
      for (var a = 0; a < size; a++) {
        var run = 0, last = 0;
        for (var b = 0; b < size; b++) {
          run = b > 0 && at(a, b) == at(a, b - 1) ? run + 1 : 1;
          if (run == 5) p += 3;
          if (run > 5) p++;
          last = (last << 1 | at(a, b)) & 0x7FF;
          if (b >= 10 && (last == 0x05D || last == 0x5D0)) p += 40;
        }
      }
    }
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final v = d[y * size + x];
        dark += v;
        if (x + 1 < size && y + 1 < size && v == d[y * size + x + 1] && v == d[(y + 1) * size + x] && v == d[(y + 1) * size + x + 1]) p += 3;
      }
    }
    return p + (dark * 20 - size * size * 10).abs() ~/ (size * size) * 10;
  }
}
