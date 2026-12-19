import 'package:material_ui/material_ui.dart';

class C {
  static const bg = Color(0xFF0E0E10);
  static const surface = Color(0xFF16161A);
  static const surface2 = Color(0xFF1E1E23);
  static const line = Color(0xFF2A2A30);
  static const text = Color(0xFFEDEDED);
  static const muted = Color(0xFF8A8A93);
  static const faint = Color(0xFF55555E);
  static const orange = Color(0xFFFF8A1F);
  static const orangeDeep = Color(0xFFE5620A);
  static const danger = Color(0xFFFF5D5D);
  // Connection states (the only non-orange accents in the UI)
  static const green = Color(0xFF3DDC84);
  static const blue = Color(0xFF4DA3FF);
  static const red = Color(0xFFFF5D5D);
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.orange,
      brightness: Brightness.dark,
    ).copyWith(
      primary: C.orange,
      onPrimary: Colors.black,
      surface: C.surface,
      onSurface: C.text,
      outline: C.line,
    ),
    scaffoldBackgroundColor: C.bg,
    fontFamily: 'Segoe UI',
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    dividerColor: C.line,
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.black : C.muted),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? C.orange : C.surface2),
      trackOutlineColor: const WidgetStatePropertyAll(C.line),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? C.orange.withValues(alpha: 0.16) : C.surface2),
        foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? C.orange : C.muted),
        side: const WidgetStatePropertyAll(BorderSide(color: C.line)),
        visualDensity: VisualDensity.compact,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: C.surface2,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.orange)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.surface2,
      contentTextStyle: TextStyle(color: C.text),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
