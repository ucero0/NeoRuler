import 'package:material_ui/material_ui.dart';

import '../../models/reading.dart';
import '../../models/reading_selection.dart';
import '../../platform.dart';
import '../../services/measure_service.dart';
import '../../services/sharer.dart';
import '../../services/text_format.dart';
import '../theme.dart';
import 'share_sheet.dart';

const _headStyle = TextStyle(color: C.faint, fontSize: 10, letterSpacing: 1.4);
const double _timeWidth = 64;

/// History table: optional name, value, time, copy, delete. Scrolls, unless
/// [inPage], where it grows to its full height inside the scrolling page.
/// On phones a long press on a row starts picking rows to share (US-3).
class History extends StatelessWidget {
  final MeasureService svc;
  final VoidCallback onCopied;
  final bool inPage;
  final bool showTime;
  final ReadingSelection selection;
  const History({
    super.key,
    required this.svc,
    required this.onCopied,
    required this.selection,
    this.inPage = false,
    this.showTime = true,
  });

  Future<void> _delete(BuildContext context, Reading r) async {
    final index = svc.history.indexOf(r);
    await svc.deleteReading(r);
    if (!context.mounted) return;
    final label = r.name.isEmpty ? svc.format(r, withUnit: true) : r.name;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Deleted $label'),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Undo',
          textColor: C.orange,
          onPressed: () => svc.restoreReading(r, index),
        ),
      ));
  }

  /// Runs [share] anchored on the tapped control; explains when the phone
  /// has no share sheet. Cancelling the sheet is silent.
  static Future<void> _share(BuildContext context, Future<void> Function(Rect? origin) share) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      await share(origin);
    } on ShareUnavailableException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  /// Shares the whole history, as text or CSV file (US-5), or starts
  /// picking rows (US-3).
  Future<void> _shareAll(BuildContext iconContext) async {
    final action = await ShareSheet.show(iconContext, offerChoose: true);
    if (action == null || !iconContext.mounted) return;
    if (action == ShareAction.choose) return selection.start();
    await _shareAs(iconContext, action, svc.history);
  }

  /// Shares the selected rows, then leaves selection mode.
  Future<void> _shareSelected(BuildContext iconContext) async {
    final action = await ShareSheet.show(iconContext, offerChoose: false);
    if (action == null || !iconContext.mounted) return;
    await _shareAs(iconContext, action, selection.selectedIn(svc.history));
    selection.stop();
  }

  Future<void> _shareAs(BuildContext context, ShareAction action, List<Reading> readings) => _share(
        context,
        (origin) => switch (action) {
          ShareAction.text => svc.shareReadings(readings, origin: origin),
          ShareAction.csv => svc.shareReadingsCsv(readings, origin: origin),
          ShareAction.choose => throw ArgumentError.value(action, 'action', 'not a share format'),
        },
      );

  @override
  Widget build(BuildContext context) {
    final items = svc.history;
    final selecting = selection.isActive;
    final list = items.isEmpty
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text('Readings appear here', style: TextStyle(color: C.faint, fontSize: 12)),
            ),
          )
        : ListView.builder(
            shrinkWrap: inPage,
            physics: inPage ? const NeverScrollableScrollPhysics() : null,
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final r = items[i];
              return _HistoryRow(
                key: ObjectKey(r),
                svc: svc,
                reading: r,
                latest: i == 0,
                showTime: showTime,
                onCopy: () async {
                  await svc.copyReading(r);
                  onCopied();
                },
                onDelete: () => _delete(context, r),
                onShare: canShare
                    ? (iconContext) => _share(iconContext, (origin) => svc.shareReading(r, origin: origin))
                    : null,
                onLongPress: canShare && !selecting ? () => selection.start(first: r) : null,
                selected: selecting ? selection.contains(r) : null,
                onToggle: () => selection.toggle(r),
              );
            },
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selecting)
          _SelectionHeader(
            count: selection.count,
            onCancel: selection.stop,
            onSelectAll: () => selection.selectAll(items),
            onShare: selection.count == 0 ? null : _shareSelected,
          )
        else
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, bottom: 6),
            child: Row(children: [
              const Expanded(child: Text('NAME', style: _headStyle)),
              const SizedBox(width: 96, child: Text('VALUE', style: _headStyle, textAlign: TextAlign.right)),
              if (showTime)
                const SizedBox(width: _timeWidth, child: Text('TIME', style: _headStyle, textAlign: TextAlign.right)),
              SizedBox(
                width: _RowIcon.size * 2 + 4,
                child: Text(items.isEmpty ? '' : '${items.length}',
                    style: _headStyle, textAlign: TextAlign.right),
              ),
              // As wide as the rows' share icon, so the columns stay aligned.
              if (canShare)
                Builder(
                  builder: (iconContext) => _RowIcon(
                    Icons.ios_share_rounded,
                    'Share all',
                    items.isEmpty ? null : () => _shareAll(iconContext),
                  ),
                ),
            ]),
          ),
        const Divider(height: 1, color: C.line),
        if (inPage) list else Expanded(child: list),
      ],
    );
  }
}

/// History header while picking rows: cancel, counter, select all, share.
class _SelectionHeader extends StatelessWidget {
  final int count;
  final VoidCallback onCancel;
  final VoidCallback onSelectAll;
  final void Function(BuildContext iconContext)? onShare; // null: disabled
  const _SelectionHeader({
    required this.count,
    required this.onCancel,
    required this.onSelectAll,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) => Row(children: [
        _RowIcon(Icons.close_rounded, 'Cancel selection', onCancel),
        const SizedBox(width: 4),
        Expanded(child: Text('$count selected', style: const TextStyle(fontSize: 13, color: C.orange))),
        TextButton(
          onPressed: onSelectAll,
          style: TextButton.styleFrom(foregroundColor: C.muted, visualDensity: VisualDensity.compact),
          child: const Text('Select all'),
        ),
        Builder(
          builder: (iconContext) => _RowIcon(
            Icons.ios_share_rounded,
            'Share selected',
            onShare == null ? null : () => onShare!(iconContext),
          ),
        ),
      ]);
}

class _HistoryRow extends StatefulWidget {
  final MeasureService svc;
  final Reading reading;
  final bool latest;
  final bool showTime;
  final VoidCallback onCopy;
  final VoidCallback onDelete;

  /// Null hides the share icon (no share sheet on this platform).
  /// Gets the icon's context, to anchor the share sheet on it.
  final void Function(BuildContext iconContext)? onShare;

  /// Starts selection mode from this row; null when not offered.
  final VoidCallback? onLongPress;

  /// Null: not selecting. Otherwise whether this row is ticked; a tap
  /// anywhere on the row calls [onToggle].
  final bool? selected;
  final VoidCallback onToggle;

  const _HistoryRow({
    super.key,
    required this.svc,
    required this.reading,
    required this.latest,
    required this.showTime,
    required this.onCopy,
    required this.onDelete,
    required this.onToggle,
    this.onShare,
    this.onLongPress,
    this.selected,
  });

  @override
  State<_HistoryRow> createState() => _HistoryRowState();
}

class _HistoryRowState extends State<_HistoryRow> {
  late final TextEditingController _name = TextEditingController(text: widget.reading.name);
  final _focus = FocusNode();
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
      setState(() {});
    });
  }

  void _commit() {
    if (_name.text.trim() != widget.reading.name) {
      widget.svc.renameReading(widget.reading, _name.text);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reading;
    final t = r.time;
    final time = '${twoDigits(t.hour)}:${twoDigits(t.minute)}:${twoDigits(t.second)}';
    final editing = _focus.hasFocus;
    final selected = widget.selected;
    final selecting = selected != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: selecting ? widget.onToggle : null,
      onLongPress: widget.onLongPress,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.only(left: 4),
          decoration: BoxDecoration(
            color: editing || _hover ? C.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          // While selecting, the row's own controls ignore taps: they toggle it.
          child: IgnorePointer(
            ignoring: selecting,
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  focusNode: _focus,
                  style: const TextStyle(fontSize: 13),
                  cursorColor: C.orange,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _focus.unfocus(),
                  onTapOutside: (_) => _focus.unfocus(),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    hintText: _hover || editing ? 'Add name' : '',
                    hintStyle: const TextStyle(color: C.faint, fontSize: 13),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: C.orange)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Tooltip(
                  // On phones a long press selects the row, so a tap shows this.
                  triggerMode: canShare ? TooltipTriggerMode.tap : null,
                  message: r.scale != 1 ? '${r.mm.toStringAsFixed(2)} mm real · 1:${plainNumber(r.scale)}' : '${r.mm.toStringAsFixed(2)} mm real',
                  child: Text(
                    widget.svc.format(r, withUnit: true),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 13,
                      color: widget.latest ? C.orange : C.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              if (widget.showTime)
                SizedBox(
                  width: _timeWidth,
                  child: Text(time,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: C.faint, fontSize: 12, fontFeatures: [FontFeature.tabularFigures()])),
                ),
              const SizedBox(width: 4),
              if (selecting)
                Checkbox(value: selected, onChanged: (_) => widget.onToggle(), activeColor: C.orange)
              else ...[
                if (widget.onShare case final onShare?)
                  Builder(
                    builder: (iconContext) =>
                        _RowIcon(Icons.ios_share_rounded, 'Share', () => onShare(iconContext)),
                  ),
                _RowIcon(Icons.copy_rounded, 'Copy value', widget.onCopy),
                _RowIcon(Icons.close_rounded, 'Delete', widget.onDelete, danger: true),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _RowIcon extends StatelessWidget {
  /// Width and height of the tap target (phones enlarge it to 48 dp).
  static const double size = 28;

  final IconData icon;
  final String tip;
  final VoidCallback? onTap; // null: disabled
  final bool danger;
  const _RowIcon(this.icon, this.tip, this.onTap, {this.danger = false});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tip,
        onPressed: onTap,
        icon: Icon(icon, size: 15),
        color: C.faint,
        hoverColor: (danger ? C.danger : C.orange).withValues(alpha: 0.12),
        highlightColor: (danger ? C.danger : C.orange).withValues(alpha: 0.2),
        constraints: const BoxConstraints.tightFor(width: size, height: size),
        padding: EdgeInsets.zero,
        splashRadius: 14,
      );
}
