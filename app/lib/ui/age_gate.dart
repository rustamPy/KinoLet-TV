import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/profile.dart';
import '../core/settings.dart';
import 'widgets.dart';

/// The warning for a mark (16 or 18) the viewer agrees to.
String ageWarning(int mark) => mark >= 18
    ? 'Мне есть 18 лет. Понимаю, что в фильмах 18+ и в комментариях других людей бывают откровенные сцены, '
        'насилие и грубость, и смотрю на свой риск.'
    : 'Мне есть 16 лет. Понимаю, что в фильмах 16+ бывают насилие, грубость и откровенные сцены, и смотрю на свой риск.';

/// True when the viewer may open a title marked [mark]+ (the page's "Возраст"). Nothing is asked:
/// only a birth year given in the profile keeps a younger viewer out.
Future<bool> ageCheck(BuildContext context, int mark) async {
  if (mark < 16) return true;
  final age = Settings.shared.age;
  if (age != null && age < mark) {
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Фильм $mark+'),
        content: Text('По году рождения ($age) смотреть его пока нельзя. Год рождения меняется в профиле.'),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Понятно'))],
      ),
    );
    return false;
  }
  return true;
}

/// The birth year, from the profile.
class AgeDialog extends StatefulWidget {
  const AgeDialog({super.key});

  @override
  State<AgeDialog> createState() => _AgeDialogState();
}

class _AgeDialogState extends State<AgeDialog> {
  late final year = TextEditingController(text: Settings.shared.birthYear == 0 ? '' : '${Settings.shared.birthYear}');

  int? get _year {
    final y = int.tryParse(year.text.trim());
    final now = DateTime.now().year;
    return y != null && y > now - 110 && y <= now - 3 ? y : null;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Год рождения'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Up and Down leave the field for the remote: a one-line field took them for the caret, so
        // on a TV the checkbox under it couldn't be reached (20.12). The keyboard's "next" goes on too.
        Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(TraversalDirection.down, ignoreTextFields: false),
            SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(TraversalDirection.up, ignoreTextFields: false),
          },
          child: TextField(
            controller: year,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => FocusScope.of(context).nextFocus(),
            maxLength: 4,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Год рождения', hintText: 'например, 2001', counterText: ''),
          ),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
        TextButton(
          onPressed: _year == null
              ? null
              : () {
                  Settings.shared.setBirthYear(_year!);
                  Profile.shared.pushBirthYear();
                  Navigator.pop(context, true);
                },
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}

/// A small "18+" tag for the title page.
class AgeMark extends StatelessWidget {
  const AgeMark(this.mark, {super.key});
  final int mark;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: mark >= 18 ? Colors.redAccent : Colors.white38),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text('$mark+',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: mark >= 18 ? Colors.redAccent : AppColors.secondary)),
      );
}

/// The profile line for the birth year.
Widget birthYearTile(BuildContext context, Widget icon) => ListenableBuilder(
      listenable: Settings.shared,
      builder: (context, _) => ListTile(
        leading: icon,
        title: const Text('Год рождения'),
        subtitle: Text(
            Settings.shared.birthYear == 0
                ? 'Не указан: открываются все фильмы'
                : '${Settings.shared.birthYear}',
            style: const TextStyle(color: AppColors.secondary, fontSize: 12)),
        trailing: const Icon(CupertinoIcons.pencil, size: 18, color: AppColors.secondary),
        onTap: () => showDialog<bool>(context: context, builder: (_) => const AgeDialog()),
      ),
    );
