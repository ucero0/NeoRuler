import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/reading_selection.dart';
import '../../services/measure_service.dart';
import '../app_window.dart';
import '../link_style.dart';
import '../theme.dart';
import '../updates.dart';
import 'history.dart';
import 'measure_button.dart';
import 'reading_view.dart';
import 'top_bar.dart';

/// Below this body height the fixed layout would be cut off.
const double _minFixedHeight = 520;

/// Below this body width the history hides its TIME column, so the name
/// keeps some room next to the 48 dp touch targets of phones.
const double _minTimeColumnWidth = 420;

class HomePage extends StatefulWidget {
  final MeasureService svc;
  final AppWindow? window; // null: no window controls (phones)
  final Updates? updates;
  const HomePage({super.key, required this.svc, this.window, this.updates});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  final _selection = ReadingSelection();
  bool _copied = false;

  MeasureService get svc => widget.svc;

  @override
  void dispose() {
    _glow.dispose();
    _pulse.dispose();
    _selection.dispose();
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
        child: _BackLeavesSelection(
          selection: _selection,
          child: Scaffold(
            body: ListenableBuilder(
              listenable: Listenable.merge([svc, _selection, widget.updates]),
              builder: (context, _) => Column(
                children: [
                  TopBar(svc: svc, window: widget.window, updates: widget.updates, pulse: _pulse),
                  Expanded(
                    // Short screens (Z Flip cover screen, landscape): the whole
                    // page scrolls. Taller ones: only the history scrolls.
                    child: SafeArea(
                      top: false,
                      child: LayoutBuilder(builder: (context, box) {
                        final short = box.maxHeight < _minFixedHeight;
                        final history = History(
                          svc: svc,
                          onCopied: _flashCopied,
                          inPage: short,
                          showTime: box.maxWidth >= _minTimeColumnWidth,
                          selection: _selection,
                        );
                        final content = Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            children: [
                              SizedBox(height: short ? 8 : 28),
                              ReadingView(svc: svc, glow: _glow, copied: _copied),
                              SizedBox(height: short ? 16 : 32),
                              MeasureButton(busy: svc.busy, glow: _glow, onTap: _measure),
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
        ),
    );
  }
}

/// While rows are being selected, the back button leaves selection mode
/// instead of closing the app.
class _BackLeavesSelection extends StatelessWidget {
  final ReadingSelection selection;
  final Widget child;
  const _BackLeavesSelection({required this.selection, required this.child});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: selection,
        builder: (context, child) => PopScope(
          canPop: !selection.isActive,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) selection.stop();
          },
          child: child!,
        ),
        child: child,
      );
}
