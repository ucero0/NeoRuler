import 'package:material_ui/material_ui.dart';

import '../../shared/models/link_state.dart';
import '../../shared/services/measure_service.dart';
import '../../shared/ui/theme.dart';
import 'update_service.dart';

/// "NeoRuler x.y.z is available": release notes, then download, install and restart.
Future<void> showUpdateDialog(BuildContext context, UpdateService updates, MeasureService svc) =>
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(updates: updates, svc: svc),
    );

class _UpdateDialog extends StatelessWidget {
  final UpdateService updates;
  final MeasureService svc;
  const _UpdateDialog({required this.updates, required this.svc});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([updates, svc]),
        builder: (context, _) {
          final r = updates.available;
          if (r == null) return const SizedBox.shrink();
          final phase = updates.phase;
          final close = Navigator.of(context).pop;
          return AlertDialog(
            backgroundColor: C.surface,
            title: Text('NeoRuler ${r.version} is available'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('You have ${updates.current ?? 'an older version'} → ${r.version}',
                      style: const TextStyle(color: C.muted, fontSize: 13)),
                  const SizedBox(height: 12),
                  if (phase == UpdatePhase.downloading) ...[
                    LinearProgressIndicator(value: updates.progress),
                    const SizedBox(height: 8),
                    Text('Downloading… ${((updates.progress ?? 0) * 100).round()}%',
                        style: const TextStyle(color: C.muted, fontSize: 13)),
                  ] else if (phase == UpdatePhase.installing) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    const Text('Installing… NeoRuler will reopen when it is done.',
                        style: TextStyle(color: C.muted, fontSize: 13)),
                  ] else ...[
                    if (r.notes.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: SingleChildScrollView(
                          child: Text(r.notes, style: const TextStyle(fontSize: 13)),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () => openUrl(r.pageUrl),
                        child: const Text('View on GitHub'),
                      ),
                    ),
                    if (svc.link == LinkState.connected && updates.installed)
                      const Text(
                          'Updating ends the ruler session; NeoRuler reconnects after it restarts.',
                          style: TextStyle(color: C.faint, fontSize: 12)),
                    if (phase == UpdatePhase.failed && updates.error != null) ...[
                      const SizedBox(height: 8),
                      Text(updates.error!, style: const TextStyle(color: C.danger, fontSize: 12)),
                    ],
                  ],
                ],
              ),
            ),
            actions: switch (phase) {
              UpdatePhase.downloading => [
                  TextButton(onPressed: updates.cancel, child: const Text('Cancel')),
                ],
              UpdatePhase.installing => const [],
              _ => [
                  TextButton(
                    onPressed: () {
                      updates.dismiss();
                      close();
                    },
                    child: const Text('Later'),
                  ),
                  if (updates.installed)
                    FilledButton(
                      onPressed: () => updates.updateNow(svc.shutdown),
                      child: Text(phase == UpdatePhase.failed ? 'Retry' : 'Update now'),
                    )
                  else
                    FilledButton(
                      onPressed: () {
                        openUrl(r.pageUrl);
                        close();
                      },
                      child: const Text('Download'),
                    ),
                ],
            },
          );
        },
      );
}
