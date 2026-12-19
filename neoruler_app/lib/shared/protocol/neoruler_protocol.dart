/// NeoRuler BLE protocol (ported from the tested Python client `neoruler.py`).
///
/// Frames are ASCII hex text:  "AB" + NO(2 hex) + CONTENT(hex) + CHK(2 hex)
/// CHK = XOR of the NO byte and every CONTENT byte.
/// Commands are written to fff1; replies and data arrive as notifications on fff2.
library;

import 'dart:convert';
import 'dart:typed_data';

class NeoRulerUuids {
  static const service = '0000fff0-0000-1000-8000-00805f9b34fb';
  static const write = '0000fff1-0000-1000-8000-00805f9b34fb';
  static const notify = '0000fff2-0000-1000-8000-00805f9b34fb';
  static const deviceName = 'NeoRuler';
}

/// Command numbers used with the NeoRuler (from the Meazor app's `No` class).
/// Never add 09 (factory reset) or 05/06/07 (firmware upgrade) here.
class Cmd {
  static const roller = '01';
  static const getFirmware = '04';
  static const getBattery = '10';
  static const getSettings = 'B0';
  static const dataSwitch = 'B6';
  static const readDistance = 'B7';
}

class Frame {
  final String no;
  final String content;
  final bool checksumOk;
  const Frame(this.no, this.content, this.checksumOk);

  @override
  String toString() => 'AB$no$content';
}

int _xor(String no, String content) {
  var chk = int.parse(no, radix: 16);
  for (var i = 0; i + 1 < content.length; i += 2) {
    chk ^= int.parse(content.substring(i, i + 2), radix: 16);
  }
  return chk;
}

/// Builds a command frame, e.g. build('B6', '01') -> "ABB601B7" as bytes.
Uint8List buildFrame(String no, [String content = '']) {
  final chk = _xor(no, content).toRadixString(16).padLeft(2, '0');
  return Uint8List.fromList(ascii.encode('AB$no$content$chk'.toUpperCase()));
}

/// Parses a complete frame; returns null if it is not a frame.
Frame? parseFrame(String text) {
  final s = text.trim().toUpperCase();
  if (!s.startsWith('AB') || s.length < 6 || s.length.isOdd) return null;
  final no = s.substring(2, 4);
  final content = s.substring(4, s.length - 2);
  final chk = s.substring(s.length - 2);
  try {
    return Frame(no, content, _xor(no, content) == int.parse(chk, radix: 16));
  } on FormatException {
    return null;
  }
}

/// Re-assembles frames that may arrive split over several notifications
/// (small MTU on Android). Emits a frame once its checksum is valid.
class FrameAssembler {
  String _buf = '';

  Frame? add(Uint8List data) {
    final chunk = ascii.decode(data, allowInvalid: true).trim().toUpperCase();
    if (chunk.startsWith('AB') && _buf.isNotEmpty && parseFrame(_buf)?.checksumOk != true) {
      _buf = chunk; // a new frame started; drop the incomplete one
    } else {
      _buf += chunk;
    }
    final f = parseFrame(_buf);
    if (f != null && f.checksumOk) {
      _buf = '';
      return f;
    }
    if (_buf.length > 128) _buf = ''; // garbage guard
    return null;
  }
}

/// B7 reply: real-world distance in 0.01 mm (confirmed on the device).
double distanceMm(String content) => int.parse(content, radix: 16) / 100.0;

/// 10 reply: battery level 0..4.
int batteryLevel(String content) => int.parse(content, radix: 16);
