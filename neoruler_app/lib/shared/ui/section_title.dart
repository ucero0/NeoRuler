import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Orange upper-case heading of a section in a bottom sheet.
class SectionTitle extends StatelessWidget {
  final String text;
  final double gapBelow;
  const SectionTitle(this.text, {super.key, this.gapBelow = 0});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: gapBelow),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                color: C.orange, fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w600)),
      );
}
