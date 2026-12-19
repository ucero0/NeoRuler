import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../services/measure_service.dart';
import '../services/sharer.dart';
import '../services/text_format.dart';
import 'device_sheet.dart';
import 'link_style.dart';
import 'settings_sheet.dart';
import 'theme.dart';

final bool isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// Only phones have a share sheet (mail, WhatsApp, ...). Read on each build,
/// so tests can override the platform.
bool get _canShare =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

/// Below this body height the fixed layout would be cut off.
const double _minFixedHeight = 520;

/// Below this body width the history hides its TIME column, so the name
/// keeps some room next to the 48 dp touch targets of phones.
const double _minTimeColumnWidth = 420;

Window? get _window => isDesktop ? WindowManager.instance.getCurrent() : null;

class HomePage extends StatefulWidget {
  final MeasureService svc;
  const HomePage({super.key, required this.svc});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  bool _copied = false;

  MeasureService get svc => widget.svc;

  @override
  void dispose() {
    _glow.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _measure() async {
    if (svc.busy) return;
    try {
      await svc.measure();
      _flashCopied();
    } catch (_) {/* error shown from svc.error */}
  }

  void _flashCopied() {
    _glow.forward(from: 0);
    setState(() => _copied = true);
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
        autofocus: true,
        onKeyEvent: (node, e) {
          // Space / Enter measure - but not while typing a name.
          if (e is! KeyDownEvent) return KeyEventResult.ignored;
          if (e.logicalKey != LogicalKeyboardKey.space &&
              e.logicalKey != LogicalKeyboardKey.enter) {
            return KeyEventResult.ignored;
          }
          final ctx = FocusManager.instance.primaryFocus?.context;
          if (ctx != null && ctx.findAncestorWidgetOfExactType<EditableText>() != null) {
            return KeyEventResult.ignored;
          }
          _measure();
          return KeyEventResult.handled;
        },
        child: Scaffold(
          body: ListenableBuilder(
            listenable: svc,
            builder: (context, _) => Column(
              children: [
                _TopBar(svc: svc, pulse: _pulse),
                Expanded(
                  // Short screens (Z Flip cover screen, landscape): the whole
                  // page scrolls. Taller ones: only the history scrolls.
                  child: SafeArea(
                    top: false,
                    child: LayoutBuilder(builder: (context, box) {
                      final short = box.maxHeight < _minFixedHeight;
                      final history = _History(
                        svc: svc,
                        onCopied: _flashCopied,
                        inPage: short,
                        showTime: box.maxWidth >= _minTimeColumnWidth,
                      );
                      final content = Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            SizedBox(height: short ? 8 : 28),
                            _ReadingView(svc: svc, glow: _glow, copied: _copied),
                            SizedBox(height: short ? 16 : 32),
                            _MeasureButton(busy: svc.busy, glow: _glow, onTap: _measure),
                            const SizedBox(height: 14),
                            SizedBox(
                              height: 18,
                              child: Text(
                                svc.error ?? svc.link.hint,
                                style: TextStyle(
                                    color: svc.error != null ? C.danger : C.faint, fontSize: 12),
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (short) history else Expanded(child: history),
                          ],
                        ),
                      );
                      return short ? SingleChildScrollView(child: content) : content;
                    }),
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
}

// ---------------------------------------------------------------- top bar

class _TopBar extends StatelessWidget {
  final MeasureService svc;
  final Animation<double> pulse;
  const _TopBar({required this.svc, required this.pulse});

  @override
  Widget build(BuildContext context) {
    final bar = SizedBox(
      height: 48,
      child: Row(
        children: [
          const SizedBox(width: 8),
          // Always-visible device chip: state dot + name + battery -> device menu.
          Tooltip(
            message: '${svc.link.label} — ruler menu',
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => showDeviceSheet(context, svc, pulse),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(children: [
                  StatusDot(state: svc.link, pulse: pulse),
                  const SizedBox(width: 10),
                  const Text('NeoRuler',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
                  const SizedBox(width: 8),
                  if (svc.battery != null && svc.link == LinkState.connected) ...[
                    _Battery(level: svc.battery!),
                    const SizedBox(width: 4),
                  ],
                  const Icon(Icons.expand_more_rounded, size: 16, color: C.faint),
                ]),
              ),
            ),
          ),
          const Spacer(),
          if (isDesktop)
            _IconBtn(
              svc.settings.alwaysOnTop ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              'Always on top',
              () async {
                await svc.updateSettings((s) => s.alwaysOnTop = !s.alwaysOnTop);
                _window?.isAlwaysOnTop = svc.settings.alwaysOnTop;
              },
              active: svc.settings.alwaysOnTop,
            ),
          _IconBtn(Icons.tune_rounded, 'Settings', () => showSettings(context, svc)),
          if (isDesktop) ...[
            _IconBtn(Icons.remove_rounded, 'Minimize', () => _window?.minimize()),
            _IconBtn(Icons.close_rounded, 'Close', () => _window?.close()), // session ended in main.dart
          ],
          const SizedBox(width: 8),
        ],
      ),
    );
    if (!isDesktop) return SafeArea(bottom: false, child: bar);
    return DragToMoveArea(child: bar);
  }
}


class _Battery extends StatelessWidget {
  final int level; // 0..4
  const _Battery({required this.level});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Battery ${level * 25}%',
        child: Row(children: [
          for (var i = 0; i < 4; i++)
            Container(
              width: 4,
              height: 10,
              margin: const EdgeInsets.only(right: 2),
              decoration: BoxDecoration(
                color: i < level ? C.muted : C.line,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
        ]),
      );
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool active;
  const _IconBtn(this.icon, this.tip, this.onTap, {this.active = false});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tip,
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: active ? C.orange : C.muted),
        splashRadius: 18,
        visualDensity: VisualDensity.compact,
      );
}

// ---------------------------------------------------------------- reading

class _ReadingView extends StatelessWidget {
  final MeasureService svc;
  final Animation<double> glow;
  final bool copied;
  const _ReadingView({required this.svc, required this.glow, required this.copied});

  @override
  Widget build(BuildContext context) {
    final r = svc.last;
    final s = svc.settings;
    final scaleText = s.scale == 1 ? '' : '  ·  1:${plainNumber(s.scale)}';
    return Column(
      children: [
        AnimatedBuilder(
          animation: glow,
          builder: (_, child) {
            final t = Curves.easeOut.transform(1 - glow.value);
            return Text(
              r == null ? '—' : svc.format(r),
              style: TextStyle(
                fontSize: 68,
                fontWeight: FontWeight.w300,
                height: 1,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: Color.lerp(C.text, C.orange, glow.isAnimating ? t : 0),
                shadows: glow.isAnimating
                    ? [Shadow(color: C.orange.withValues(alpha: 0.6 * t), blurRadius: 28 * t)]
                    : null,
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Text(
          '${(r?.unit ?? s.unit).label}$scaleText',
          style: const TextStyle(color: C.orange, fontSize: 15, letterSpacing: 1),
        ),
        const SizedBox(height: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: copied
              ? Container(
                  key: const ValueKey('copied'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: C.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: C.orange.withValues(alpha: 0.4)),
                  ),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_rounded, size: 14, color: C.orange),
                    SizedBox(width: 4),
                    Text('Copied', style: TextStyle(color: C.orange, fontSize: 12)),
                  ]),
                )
              : Text(
                  key: const ValueKey('real'),
                  r == null ? 'Press Measure to read the ruler' : '${r.mm.toStringAsFixed(2)} mm real',
                  style: const TextStyle(color: C.faint, fontSize: 12),
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- button

class _MeasureButton extends StatefulWidget {
  final bool busy;
  final Animation<double> glow;
  final VoidCallback onTap;
  const _MeasureButton({required this.busy, required this.glow, required this.onTap});

  @override
  State<_MeasureButton> createState() => _MeasureButtonState();
}

class _MeasureButtonState extends State<_MeasureButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: widget.glow,
          builder: (_, _) {
            final burst = widget.glow.isAnimating ? 1 - widget.glow.value : 0.0;
            return AnimatedScale(
              scale: _down ? 0.96 : 1,
              duration: const Duration(milliseconds: 90),
              child: Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [C.orange, C.orangeDeep],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: C.orange.withValues(alpha: (_hover ? 0.45 : 0.28) + 0.4 * burst),
                      blurRadius: (_hover ? 34 : 24) + 30 * burst,
                      spreadRadius: 1 + 6 * burst,
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(2.5),
                child: Container(
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: C.surface),
                  child: Center(
                    child: widget.busy
                        ? const SizedBox(
                            width: 30,
                            height: 30,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: C.orange),
                          )
                        : const Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.straighten_rounded, color: C.orange, size: 30),
                            SizedBox(height: 6),
                            Text('Measure',
                                style: TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                          ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- history

const _headStyle = TextStyle(color: C.faint, fontSize: 10, letterSpacing: 1.4);
const double _timeWidth = 64;

/// History table: optional name, value, time, copy, delete. Scrolls, unless
/// [inPage], where it grows to its full height inside the scrolling page.
class _History extends StatelessWidget {
  final MeasureService svc;
  final VoidCallback onCopied;
  final bool inPage;
  final bool showTime;
  const _History({
    required this.svc,
    required this.onCopied,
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

  /// Asks text or CSV file (US-5), then shares the whole history.
  Future<void> _shareAll(BuildContext iconContext) async {
    final format = await _ShareFormatSheet.show(iconContext);
    if (format == null || !iconContext.mounted) return;
    await _share(
      iconContext,
      (origin) => switch (format) {
        _ShareFormat.text => svc.shareHistory(origin: origin),
        _ShareFormat.csv => svc.shareHistoryCsv(origin: origin),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = svc.history;
    final canShare = _canShare;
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
              );
            },
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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

enum _ShareFormat { text, csv }

/// Bottom sheet: share the history as text or as a CSV file.
class _ShareFormatSheet extends StatelessWidget {
  const _ShareFormatSheet();

  /// The picked format, or null when the sheet is dismissed.
  static Future<_ShareFormat?> show(BuildContext context) => showModalBottomSheet<_ShareFormat>(
        context: context,
        backgroundColor: C.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => const _ShareFormatSheet(),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _option(context, Icons.notes_rounded, 'As text', 'For WhatsApp or the body of a mail', _ShareFormat.text),
            _option(context, Icons.table_chart_outlined, 'As CSV file', 'Opens in Excel', _ShareFormat.csv),
          ]),
        ),
      );

  Widget _option(BuildContext context, IconData icon, String title, String hint, _ShareFormat format) => ListTile(
        leading: Icon(icon, color: C.orange),
        title: Text(title),
        subtitle: Text(hint, style: const TextStyle(color: C.faint, fontSize: 12)),
        onTap: () => Navigator.pop(context, format),
      );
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

  const _HistoryRow({
    super.key,
    required this.svc,
    required this.reading,
    required this.latest,
    required this.showTime,
    required this.onCopy,
    required this.onDelete,
    this.onShare,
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
    final time =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    final editing = _focus.hasFocus;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.only(left: 4),
        decoration: BoxDecoration(
          color: editing || _hover ? C.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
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
          if (widget.onShare case final onShare?)
            Builder(
              builder: (iconContext) =>
                  _RowIcon(Icons.ios_share_rounded, 'Share', () => onShare(iconContext)),
            ),
          _RowIcon(Icons.copy_rounded, 'Copy value', widget.onCopy),
          _RowIcon(Icons.close_rounded, 'Delete', widget.onDelete, danger: true),
        ]),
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
