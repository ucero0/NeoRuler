import 'package:material_ui/material_ui.dart';

import '../models/length_unit.dart';
import '../models/reading.dart';
import '../models/settings.dart';
import '../services/measure_service.dart';
import 'platform.dart';
import 'theme.dart';
import 'updates.dart';

Future<void> showSettings(BuildContext context, MeasureService svc, {Updates? updates}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _SettingsSheet(svc: svc, version: updates?.currentVersion),
  );
}

class _SettingsSheet extends StatefulWidget {
  final MeasureService svc;
  final String? version;
  const _SettingsSheet({required this.svc, this.version});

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

  /// A made-up reading with a name and a scale, so the sharing preview
  /// shows every part that can be turned off.
  Reading get _example => Reading(4.906, 245.3, widget.svc.settings.unit, 50, DateTime.now(), name: 'Wall A');

  Future<void> _set(void Function(Settings s) f) async {
    await widget.svc.updateSettings(f);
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
            if (canShare) ...[
              const SizedBox(height: 16),
              const _Title('Sharing'),
              _Switch('Include name', s.share.includeName,
                  (v) => _set((s) => s.share = s.share.copyWith(includeName: v))),
              _Switch('Include scale', s.share.includeScale,
                  (v) => _set((s) => s.share = s.share.copyWith(includeScale: v))),
              _Switch('Include date and time', s.share.includeDateTime,
                  (v) => _set((s) => s.share = s.share.copyWith(includeDateTime: v))),
              const _Label('Example'),
              Text(widget.svc.shareText.line(_example), style: const TextStyle(color: C.faint, fontSize: 13)),
            ],
            if (widget.version != null) ...[
              const SizedBox(height: 12),
              Center(
                child: Text('NeoRuler ${widget.version}',
                    style: const TextStyle(color: C.faint, fontSize: 12)),
              ),
            ],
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
  const _Switch(this.label, this.value, this.onChanged);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 14)),
            ]),
          ),
          Switch(value: value, onChanged: onChanged),
        ]),
      );
}
