import 'package:shared_preferences/shared_preferences.dart';

import 'length_unit.dart';
import 'share_options.dart';

class Settings {
  LengthUnit unit = LengthUnit.mm;
  double scale = 1; // drawing scale 1:N
  int decimals = 2;
  bool includeUnit = false; // in the clipboard text
  bool decimalComma = false;
  String? rulerId; // remembered ruler (BLE address); null = first NeoRuler found
  bool alwaysOnTop = false;
  ShareOptions share = const ShareOptions(); // what a shared text line contains

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    unit = LengthUnit.values[p.getInt('unit') ?? 0];
    scale = p.getDouble('scale') ?? 1;
    decimals = p.getInt('decimals') ?? 2;
    includeUnit = p.getBool('includeUnit') ?? false;
    decimalComma = p.getBool('decimalComma') ?? false;
    rulerId = p.getString('rulerId');
    alwaysOnTop = p.getBool('alwaysOnTop') ?? false;
    share = ShareOptions(
      includeName: p.getBool('shareName') ?? true,
      includeScale: p.getBool('shareScale') ?? true,
      includeDateTime: p.getBool('shareDateTime') ?? true,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('unit', unit.index);
    await p.setDouble('scale', scale);
    await p.setInt('decimals', decimals);
    await p.setBool('includeUnit', includeUnit);
    await p.setBool('decimalComma', decimalComma);
    if (rulerId == null) { await p.remove('rulerId'); } else { await p.setString('rulerId', rulerId!); }
    await p.setBool('alwaysOnTop', alwaysOnTop);
    await p.setBool('shareName', share.includeName);
    await p.setBool('shareScale', share.includeScale);
    await p.setBool('shareDateTime', share.includeDateTime);
  }
}
