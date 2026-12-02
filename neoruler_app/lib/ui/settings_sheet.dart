import 'package:flutter/material.dart';

import '../api/local_api.dart';
import '../services/measure_service.dart';
import 'theme.dart';

Future<void> showSettings(BuildContext context, MeasureService svc, LocalApi api) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _SettingsSheet(svc: svc, api: api),
  );
}

class _SettingsSheet extends StatefulWidget {
  final MeasureService svc;
  final LocalApi api;
  const _SettingsSheet({required this.svc, required this.api});

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late final TextEditingController _scale;

  @override
  void initState() {
    super.initState();
    final s = widget.svc.settings.scale;
    _scale = TextEditingController(
        text: s == s.roundToDouble() ? s.toInt().toString() : s.toString());
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  Future<void> _set(void Function(Settings s) f, {bool restartApi = false}) async {
    await widget.svc.updateSettings(f);
    if (restartApi) await widget.api.start();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.svc.settings;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            const _Title('Reading'),
            const _Label('Unit'),
            SegmentedButton<LengthUnit>(
              showSelectedIcon: false,
              segments: [
                for (final u in LengthUnit.values) ButtonSegment(value: u, label: Text(u.label)),
              ],
              selected: {s.unit},
              onSelectionChanged: (v) => _set((s) => s.unit = v.first),
            ),
            const _Label('Drawing scale'),
            Row(children: [
              const Text('1 :  ', style: TextStyle(color: C.muted, fontSize: 16)),
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _scale,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (t) {
                    final v = double.tryParse(t.replaceAll(',', '.'));
                    if (v != null && v > 0) _set((s) => s.scale = v);
                  },
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Value = real mm in the unit above × scale',
                    style: TextStyle(color: C.faint, fontSize: 12)),
              ),
            ]),
            const _Label('Decimals'),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [for (var i = 0; i <= 4; i++) ButtonSegment(value: i, label: Text('$i'))],
              selected: {s.decimals},
              onSelectionChanged: (v) => _set((s) => s.decimals = v.first),
            ),
            const SizedBox(height: 8),
            _Switch('Copy with unit (e.g. "2.00 cm")', s.includeUnit,
                (v) => _set((s) => s.includeUnit = v)),
            _Switch('Decimal comma (2,00)', s.decimalComma, (v) => _set((s) => s.decimalComma = v)),
            const SizedBox(height: 12),
            const _Title('CAD integration API'),
            _Switch('Enable local API', s.apiEnabled, (v) => _set((s) => s.apiEnabled = v, restartApi: true),
                hint: widget.api.running
                    ? 'http://${s.apiLan ? '<this device IP>' : 'localhost'}:${widget.api.port}/measure'
                    : (widget.api.lastError ?? 'Stopped')),
            _Switch('Allow network access', s.apiLan, (v) => _set((s) => s.apiLan = v, restartApi: true),
                hint: 'For the Android app: lets CAD on your PC call this device over Wi-Fi. '
                    'Requests from the network need ?token=${s.apiToken}'),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  final String text;
  const _Title(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                color: C.orange, fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w600)),
      );
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(text, style: const TextStyle(color: C.muted, fontSize: 13)),
      );
}

class _Switch extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? hint;
  const _Switch(this.label, this.value, this.onChanged, {this.hint});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 14)),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: SelectableText(hint!, style: const TextStyle(color: C.faint, fontSize: 12)),
                ),
            ]),
          ),
          Switch(value: value, onChanged: onChanged),
        ]),
      );
}
