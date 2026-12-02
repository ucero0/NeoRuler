import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../api/local_api.dart';
import '../services/measure_service.dart';
import 'settings_sheet.dart';
import 'theme.dart';

final bool isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

Window? get _window => isDesktop ? WindowManager.instance.getCurrent() : null;

class HomePage extends StatefulWidget {
  final MeasureService svc;
  final LocalApi api;
  const HomePage({super.key, required this.svc, required this.api});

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
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _measure,
        const SingleActivator(LogicalKeyboardKey.enter): _measure,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: ListenableBuilder(
            listenable: svc,
            builder: (context, _) => Column(
              children: [
                _TopBar(svc: svc, api: widget.api, pulse: _pulse),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      children: [
                        const Spacer(flex: 2),
                        _ReadingView(svc: svc, glow: _glow, copied: _copied),
                        const Spacer(flex: 2),
                        _MeasureButton(busy: svc.busy, glow: _glow, onTap: _measure),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 18,
                          child: Text(
                            svc.error ?? 'Space / Enter to measure',
                            style: TextStyle(
                                color: svc.error != null ? C.danger : C.faint, fontSize: 12),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Spacer(),
                        _History(svc: svc, onCopied: _flashCopied),
                      ],
                    ),
                  ),
                ),
                _Footer(svc: svc, api: widget.api),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- top bar

class _TopBar extends StatelessWidget {
  final MeasureService svc;
  final LocalApi api;
  final Animation<double> pulse;
  const _TopBar({required this.svc, required this.api, required this.pulse});

  @override
  Widget build(BuildContext context) {
    final bar = SizedBox(
      height: 48,
      child: Row(
        children: [
          const SizedBox(width: 16),
          _StatusDot(state: svc.link, pulse: pulse),
          const SizedBox(width: 10),
          const Text('NeoRuler',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
          const SizedBox(width: 10),
          if (svc.battery != null && svc.link == LinkState.connected)
            _Battery(level: svc.battery!),
          const Spacer(),
          if (svc.link == LinkState.disconnected)
            _IconBtn(Icons.bluetooth_searching_rounded, 'Connect',
                () => svc.connect().catchError((_) {})),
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
          _IconBtn(Icons.tune_rounded, 'Settings', () => showSettings(context, svc, api)),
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

class _StatusDot extends StatelessWidget {
  final LinkState state;
  final Animation<double> pulse;
  const _StatusDot({required this.state, required this.pulse});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, _) {
        final on = state == LinkState.connected;
        final connecting = state == LinkState.connecting;
        final a = connecting ? 0.35 + 0.65 * (0.5 + 0.5 * math.sin(pulse.value * 2 * math.pi)) : 1.0;
        final color = on || connecting ? C.orange : C.faint;
        return Tooltip(
          message: state.name,
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: a),
              boxShadow: on
                  ? [BoxShadow(color: C.orange.withValues(alpha: 0.7), blurRadius: 10, spreadRadius: 1)]
                  : null,
            ),
          ),
        );
      },
    );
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
    final scaleText = s.scale == 1 ? '' : '  ·  1:${_n(s.scale)}';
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

String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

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

class _History extends StatelessWidget {
  final MeasureService svc;
  final VoidCallback onCopied;
  const _History({required this.svc, required this.onCopied});

  @override
  Widget build(BuildContext context) {
    final items = svc.history.skip(1).take(4).toList();
    if (items.isEmpty) return const SizedBox(height: 8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 6, left: 4),
          child: Text('RECENT',
              style: TextStyle(color: C.faint, fontSize: 10, letterSpacing: 1.4)),
        ),
        for (final r in items)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              await svc.copyReading(r);
              onCopied();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: Row(children: [
                Text(svc.format(r, withUnit: true),
                    style: const TextStyle(
                        fontSize: 14, fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(width: 8),
                if (r.scale != 1)
                  Text('1:${_n(r.scale)}', style: const TextStyle(color: C.faint, fontSize: 12)),
                const Spacer(),
                Text(
                  '${r.time.hour.toString().padLeft(2, '0')}:${r.time.minute.toString().padLeft(2, '0')}:${r.time.second.toString().padLeft(2, '0')}',
                  style: const TextStyle(color: C.faint, fontSize: 12),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.copy_rounded, size: 14, color: C.faint),
              ]),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

// ---------------------------------------------------------------- footer

class _Footer extends StatelessWidget {
  final MeasureService svc;
  final LocalApi api;
  const _Footer({required this.svc, required this.api});

  @override
  Widget build(BuildContext context) {
    final s = svc.settings;
    final text = api.running
        ? 'API  ${s.apiLan ? 'network' : 'localhost'}:${api.port}'
        : (api.lastError != null ? 'API error' : 'API off');
    return Container(
      height: 30,
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.line))),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: api.running ? C.orange.withValues(alpha: 0.8) : C.faint,
          ),
        ),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(color: C.faint, fontSize: 11)),
      ]),
    );
  }
}
