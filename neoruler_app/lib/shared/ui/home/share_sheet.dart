import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// What the share sheet offers: a format, or picking rows first.
enum ShareAction { text, csv, choose }

/// Bottom sheet: share as text or as a CSV file, or choose the rows first.
class ShareSheet extends StatelessWidget {
  final bool offerChoose;
  const ShareSheet({super.key, required this.offerChoose});

  /// The picked action, or null when the sheet is dismissed.
  static Future<ShareAction?> show(BuildContext context, {required bool offerChoose}) =>
      showModalBottomSheet<ShareAction>(
        context: context,
        backgroundColor: C.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => ShareSheet(offerChoose: offerChoose),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _option(context, Icons.notes_rounded, 'As text', 'For WhatsApp or the body of a mail', ShareAction.text),
            _option(context, Icons.table_chart_outlined, 'As CSV file', 'Opens in Excel', ShareAction.csv),
            if (offerChoose)
              _option(context, Icons.checklist_rounded, 'Choose measurements…', 'Tick the rows to send',
                  ShareAction.choose),
          ]),
        ),
      );

  Widget _option(BuildContext context, IconData icon, String title, String hint, ShareAction action) => ListTile(
        leading: Icon(icon, color: C.orange),
        title: Text(title),
        subtitle: Text(hint, style: const TextStyle(color: C.faint, fontSize: 12)),
        onTap: () => Navigator.pop(context, action),
      );
}
