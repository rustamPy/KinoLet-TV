import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kinolet/core/providers/site_provider.dart';
import 'package:kinolet/core/settings.dart';
import 'package:kinolet/core/updater.dart';

void main() {
  test('a newer release of this app is found, the same or an older one is not', () {
    final body = jsonEncode({
      'tag_name': 'v1.0.6',
      'body': '**Новое в 1.0.6**\n- **Поиск:** снова находит.\n- Второе.\n\n**Mac**\n- другое',
    });
    final u = Updater.ourRelease(body, '1.0.5')!;
    expect(u.version, '1.0.6');
    expect(u.notes, 'Поиск: снова находит.\nВторое.');
    expect(Updater.ourRelease(body, '1.0.6'), isNull);
    expect(Updater.ourRelease(body, '1.0.10'), isNull);
    expect(() => Updater.ourRelease('{"message":"rate limit"}', '1.0.5'), throwsFormatException);
  });

  test('never chosen: Kinogo and 1080p; "auto" chosen stays', () async {
    SharedPreferences.setMockInitialValues({});
    final s = Settings.shared;
    await s.load();
    expect(s.site, SiteProvider.kinogo);
    expect(s.quality, 1080);
    s.setQuality(null);
    await s.load();
    expect(s.quality, isNull);
  });
}
