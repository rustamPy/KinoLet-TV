import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinolet/ui/splash.dart';
import 'package:kinolet/ui/widgets.dart';

void main() {
  testWidgets('on a busy TV the opening animation waits for frames in time', (t) async {
    Orientation2.tv = true;
    addTearDown(() => Orientation2.tv = false);
    await t.pumpWidget(const MaterialApp(home: Splash()));
    final logo = find.descendant(of: find.byType(Splash), matching: find.byType(Opacity));
    double shown() => t.widget<Opacity>(logo).opacity;
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 150)); // the main page is being built
    }
    expect(shown(), 0);
    expect(Splash.covers.value, isTrue);
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(shown(), 1);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(logo, findsNothing);
    expect(Splash.covers.value, isFalse);
  });
}
