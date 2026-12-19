import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class MeasureButton extends StatefulWidget {
  final bool busy;
  final Animation<double> glow;
  final VoidCallback onTap;
  const MeasureButton({super.key, required this.busy, required this.glow, required this.onTap});

  @override
  State<MeasureButton> createState() => _MeasureButtonState();
}

class _MeasureButtonState extends State<MeasureButton> {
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
