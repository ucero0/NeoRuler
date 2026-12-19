import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/measure_service.dart';
import 'theme.dart';

/// Colour, label and help text for each connection state, used by the dot,
/// its tooltip, the hint under the button and the device menu.
extension LinkStyle on LinkState {
  Color get color => switch (this) {
        LinkState.connected => C.green,
        LinkState.connecting => C.blue,
        LinkState.unreachable => C.red,
        LinkState.disconnected => C.faint,
      };

  String get label => switch (this) {
        LinkState.connected => 'Connected',
        LinkState.connecting => 'Connecting',
        LinkState.unreachable => 'Unreachable',
        LinkState.disconnected => 'Disconnected',
      };

  String get hint => switch (this) {
        LinkState.connected => 'Space / Enter to measure',
        LinkState.connecting => 'Looking for the ruler…',
        LinkState.unreachable => 'Ruler not reachable — retrying every 5 s',
        LinkState.disconnected => 'Disconnected — click the ruler name to connect',
      };
}

/// The status dot: green steady, blue blinking, red steady, grey.
class StatusDot extends StatelessWidget {
  final LinkState state;
  final Animation<double> pulse;
  final double size;
  const StatusDot({super.key, required this.state, required this.pulse, this.size = 9});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, _) {
        final blinking = state == LinkState.connecting;
        final a = blinking ? 0.25 + 0.75 * (0.5 + 0.5 * math.sin(pulse.value * 2 * math.pi)) : 1.0;
        final c = state.color;
        final glow = state == LinkState.connected || state == LinkState.unreachable;
        return Tooltip(
          message: state.label,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.withValues(alpha: a),
              boxShadow: glow
                  ? [BoxShadow(color: c.withValues(alpha: 0.55), blurRadius: 8, spreadRadius: 0.5)]
                  : null,
            ),
          ),
        );
      },
    );
  }
}
