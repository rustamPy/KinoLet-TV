import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'widgets.dart' show Orientation2;

/// Where Right from the rail lands in a tab: the control last used on its top page, else the one
/// nearest the page's top left corner. Worked out from the tree: a focus request takes effect only
/// after the key is handled, so looking at where the focus went saw the rail still focused, and
/// "Моё" was left with no frame and arrows that did nothing (19.12 and again 20.12).
///
/// [nav] is the tab's Navigator node. The pages under the open one stay in the tree and can take
/// the focus: with a film or the account open, Right went to a control of the hidden page and the
/// arrows seemed dead (25.12). So only the page in front counts.
FocusNode? tvLanding(FocusNode nav) {
  final box = nav.context?.findRenderObject();
  final o = box is RenderBox && box.attached ? box.localToGlobal(Offset.zero) : Offset.zero;
  final all = [
    for (final n in nav.descendants)
      if (n is! FocusScopeNode &&
          !n.skipTraversal &&
          n.canRequestFocus &&
          n.context?.mounted == true &&
          n.rect.width > 4 &&
          ModalRoute.of(n.context!)?.isCurrent != false)
        n
  ];
  for (final n in all) {
    if (n.enclosingScope?.focusedChild == n) return n;
  }
  // Rows scrolled off above are still built: not those, when there is anything in sight.
  final seen = all.where((n) => n.rect.center.dy >= o.dy).toList();
  final from = seen.isEmpty ? all : seen;
  if (from.isEmpty) return null;
  double d(FocusNode n) => (n.rect.left - o.dx) + (n.rect.top - o.dy);
  return from.reduce((a, b) => d(b) < d(a) ? b : a);
}

/// The text field that has the focus, if it is one.
EditableTextState? focusedField() =>
    FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();

/// The Samsung keyboard. While a field is connected to it the TV takes OK for itself, as "done" or as
/// a new line, even with the keyboard closed: after Back out of it nothing could open it again
/// (02.01). So a field whose keyboard is closed is let go, keeps the focus, and gets OK as a key.
class TvKeyboard {
  static const _panel = EventChannel('tizen/internal/inputpanel');
  static StreamSubscription<dynamic>? _states;
  static Timer? _closed;

  static void listen() => _states ??= _panel.receiveBroadcastStream().listen(
        (e) => state(e is Map ? '${e['state']}' : ''),
        onError: (Object _) {}, // not told: as before
      );

  /// "hide" also comes between two fields, with "show" right after it.
  @visibleForTesting
  static void state(String s) {
    _closed?.cancel();
    if (s == 'hide') _closed = Timer(const Duration(milliseconds: 300), release);
  }

  static void release() {
    _closed?.cancel();
    final f = focusedField();
    if (f == null) return;
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    SystemChannels.textInput.invokeMethod<void>('TextInput.clearClient');
    final node = f.widget.focusNode;
    // Takes the focus off too; asked back before that is applied, so nothing opens anew.
    f.connectionClosed();
    node.requestFocus();
  }
}

/// On a TV a field of several lines is one text all the same: its keyboard's OK sends, not a new line.
TextInputType? get tvLines => Orientation2.tv ? TextInputType.text : null;

/// OK on a text field reached by the arrows opens the keyboard; anywhere else OK is a press.
class TvKeyboardIntent extends Intent {
  const TvKeyboardIntent();
}

class TvKeyboardAction extends Action<TvKeyboardIntent> {
  @override
  bool isEnabled(TvKeyboardIntent intent) => focusedField() != null;

  @override
  void invoke(TvKeyboardIntent intent) => focusedField()?.requestKeyboard();
}
