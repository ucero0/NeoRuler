import 'package:material_ui/material_ui.dart';

import '../../models/link_state.dart';
import '../../services/measure_service.dart';
import '../app_window.dart';
import '../device_sheet.dart';
import '../link_style.dart';
import '../settings_sheet.dart';
import '../theme.dart';
import '../updates.dart';

class TopBar extends StatelessWidget {
  final MeasureService svc;
  final AppWindow? window;
  final Updates? updates;
  final Animation<double> pulse;
  const TopBar({super.key, required this.svc, this.window, this.updates, required this.pulse});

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
          // An update takes the free space, so it can show its label only when that fits.
          if (updates?.offeredVersion case final v?)
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: LayoutBuilder(
                  builder: (context, box) => _UpdateBtn(
                    version: v,
                    maxWidth: box.maxWidth,
                    onTap: () => updates!.show(context, svc),
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          if (window case final window?)
            _IconBtn(
              svc.settings.alwaysOnTop ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              'Always on top',
              () async {
                await svc.updateSettings((s) => s.alwaysOnTop = !s.alwaysOnTop);
                window.alwaysOnTop = svc.settings.alwaysOnTop;
              },
              active: svc.settings.alwaysOnTop,
            ),
          _IconBtn(Icons.tune_rounded, 'Settings', () => showSettings(context, svc, updates: updates)),
          if (window case final window?) ...[
            _IconBtn(Icons.remove_rounded, 'Minimize', window.minimize),
            _IconBtn(Icons.close_rounded, 'Close', window.close), // the window ends the session first
          ],
          const SizedBox(width: 8),
        ],
      ),
    );
    return window?.dragArea(bar) ?? SafeArea(bottom: false, child: bar);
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

/// Orange "new version" control in the header; opens the update dialog.
class _UpdateBtn extends StatelessWidget {
  final String version;
  final double maxWidth;
  final VoidCallback onTap;
  const _UpdateBtn({required this.version, required this.maxWidth, required this.onTap});

  static const _style = TextStyle(color: C.orange, fontSize: 12, fontWeight: FontWeight.w600);
  static const _iconWidth = 34.0; // 18 icon + 2 x 8 padding

  @override
  Widget build(BuildContext context) {
    final label = 'v$version';
    final labelWidth = (TextPainter(
      text: TextSpan(text: label, style: _style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout())
        .width;
    final showLabel = _iconWidth + 4 + labelWidth <= maxWidth;
    return Tooltip(
        message: 'NeoRuler $version is available — click to update',
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.system_update_alt_rounded, size: 18, color: C.orange),
              if (showLabel) ...[
                const SizedBox(width: 4),
                Text(label, style: _style),
              ],
            ]),
          ),
        ),
      );
  }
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
