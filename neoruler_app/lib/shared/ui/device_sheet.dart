import 'package:material_ui/material_ui.dart';

import '../ble/neoruler_device.dart';
import '../models/link_state.dart';
import '../services/measure_service.dart';
import 'link_style.dart';
import 'theme.dart';

/// Device menu: current ruler + state, Connect / Retry / Disconnect, and a
/// search for other NeoRulers (they all share the name; the address tells
/// them apart). The chosen ruler is remembered for the next start.
Future<void> showDeviceSheet(BuildContext context, MeasureService svc, Animation<double> pulse) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _DeviceSheet(svc: svc, pulse: pulse),
  );
}

class _DeviceSheet extends StatefulWidget {
  final MeasureService svc;
  final Animation<double> pulse;
  const _DeviceSheet({required this.svc, required this.pulse});

  @override
  State<_DeviceSheet> createState() => _DeviceSheetState();
}

class _DeviceSheetState extends State<_DeviceSheet> {
  List<NearbyRuler>? _found;
  bool _searching = false;
  String? _searchError;

  MeasureService get svc => widget.svc;

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final list = await svc.scanNearby();
      if (mounted) setState(() => _found = list);
    } catch (e) {
      if (mounted) setState(() => _searchError = e.toString());
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _use(NearbyRuler r) async {
    Navigator.of(context).pop();
    try {
      await svc.useRuler(r.id);
    } catch (_) {/* state + hint show the result */}
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) {
        final state = svc.link;
        final id = svc.rulerId;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              const _Title('Ruler'),
              const SizedBox(height: 8),
              // Current ruler + state
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: C.surface2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: C.line),
                ),
                child: Row(children: [
                  StatusDot(state: state, pulse: widget.pulse, size: 11),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('NeoRuler  ·  ${state.label}',
                          style: TextStyle(fontWeight: FontWeight.w600, color: state.color == C.faint ? C.text : state.color)),
                      const SizedBox(height: 2),
                      Text(
                        [
                          id ?? 'No ruler remembered yet',
                          if (svc.battery != null) 'battery ${svc.battery! * 25}%',
                        ].join('  ·  '),
                        style: const TextStyle(color: C.muted, fontSize: 12),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  _actionButton(state),
                ]),
              ),
              const SizedBox(height: 6),
              Text(state.hint, style: const TextStyle(color: C.faint, fontSize: 12)),
              const SizedBox(height: 18),
              Row(children: [
                const Expanded(child: _Title('Nearby rulers')),
                TextButton.icon(
                  onPressed: _searching ? null : _search,
                  icon: _searching
                      ? const SizedBox(
                          width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: C.orange))
                      : const Icon(Icons.radar_rounded, size: 16),
                  label: Text(_searching ? 'Searching…' : 'Search'),
                  style: TextButton.styleFrom(foregroundColor: C.orange),
                ),
              ]),
              if (_searchError != null)
                Text(_searchError!, style: const TextStyle(color: C.red, fontSize: 12)),
              if (_found == null && !_searching)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Search to list other NeoRulers in range. The connected ruler does not '
                      'appear here, because it stops advertising while connected.',
                      style: TextStyle(color: C.faint, fontSize: 12)),
                ),
              if (_found != null && _found!.isEmpty && !_searching)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('No other NeoRuler found. Is it on and closed in the Meazor app?',
                      style: TextStyle(color: C.faint, fontSize: 12)),
                ),
              for (final r in _found ?? const <NearbyRuler>[])
                _RulerTile(ruler: r, remembered: r.id == svc.settings.rulerId, onTap: () => _use(r)),
            ],
          ),
        );
      },
    );
  }

  Widget _actionButton(LinkState state) {
    switch (state) {
      case LinkState.connected:
        return OutlinedButton(
          onPressed: () => svc.disconnectByUser(),
          style: OutlinedButton.styleFrom(
            foregroundColor: C.text,
            side: const BorderSide(color: C.line),
            visualDensity: VisualDensity.compact,
          ),
          child: const Text('Disconnect'),
        );
      case LinkState.connecting:
        return const OutlinedButton(
          onPressed: null,
          style: ButtonStyle(visualDensity: VisualDensity.compact),
          child: Text('Connecting…'),
        );
      case LinkState.unreachable:
      case LinkState.disconnected:
        return FilledButton(
          onPressed: () => svc.retryNow().catchError((_) {}),
          style: FilledButton.styleFrom(
            backgroundColor: C.orange,
            foregroundColor: Colors.black,
            visualDensity: VisualDensity.compact,
          ),
          child: Text(state == LinkState.unreachable ? 'Retry now' : 'Connect'),
        );
    }
  }
}

class _RulerTile extends StatelessWidget {
  final NearbyRuler ruler;
  final bool remembered;
  final VoidCallback onTap;
  const _RulerTile({required this.ruler, required this.remembered, required this.onTap});

  int get _bars {
    final r = ruler.rssi ?? -100;
    if (r >= -60) return 4;
    if (r >= -70) return 3;
    if (r >= -80) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(children: [
            const Icon(Icons.straighten_rounded, size: 18, color: C.orange),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ruler.name, style: const TextStyle(fontSize: 14)),
                Text(ruler.id, style: const TextStyle(color: C.faint, fontSize: 12)),
              ]),
            ),
            if (remembered)
              const Padding(
                padding: EdgeInsets.only(right: 10),
                child: Text('remembered', style: TextStyle(color: C.muted, fontSize: 11)),
              ),
            Tooltip(
              message: '${ruler.rssi ?? '?'} dBm',
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 3,
                    height: 5.0 + i * 3,
                    margin: const EdgeInsets.only(left: 2),
                    decoration: BoxDecoration(
                      color: i < _bars ? C.muted : C.line,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
              ]),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, size: 18, color: C.faint),
          ]),
        ),
      );
}

class _Title extends StatelessWidget {
  final String text;
  const _Title(this.text);
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: const TextStyle(color: C.orange, fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w600));
}
