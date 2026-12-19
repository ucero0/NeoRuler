import 'package:material_ui/material_ui.dart';

import '../../services/measure_service.dart';
import '../../services/text_format.dart';
import '../theme.dart';

class ReadingView extends StatelessWidget {
  final MeasureService svc;
  final Animation<double> glow;
  final bool copied;
  const ReadingView({super.key, required this.svc, required this.glow, required this.copied});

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
