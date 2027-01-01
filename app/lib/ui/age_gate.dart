import 'package:flutter/material.dart';

import 'widgets.dart';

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
