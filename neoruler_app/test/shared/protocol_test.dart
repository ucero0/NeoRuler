import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:neoruler_app/shared/protocol/neoruler_protocol.dart';

Uint8List b(String s) => Uint8List.fromList(ascii.encode(s));

void main() {
  test('builds the frames the ruler accepted', () {
    expect(ascii.decode(buildFrame('B6', '01')), 'ABB601B7');
    expect(ascii.decode(buildFrame('B6', '00')), 'ABB600B6');
    expect(ascii.decode(buildFrame('B7')), 'ABB7B7');
    expect(ascii.decode(buildFrame('10')), 'AB1010');
    expect(ascii.decode(buildFrame('B0')), 'ABB0B0');
  });

  test('parses real replies captured from the ruler', () {
    final f = parseFrame('ABB7000003E95D')!;
    expect(f.no, 'B7');
    expect(f.checksumOk, isTrue);
    expect(distanceMm(f.content), closeTo(10.01, 1e-9));

    final bat = parseFrame('AB100414')!;
    expect(bat.checksumOk, isTrue);
    expect(batteryLevel(bat.content), 4);

    expect(parseFrame('ABB0028F5C28028F5C2802010200000055C1C5FFC966B0')!.checksumOk, isTrue);
    expect(parseFrame('ABB7000003E95E')!.checksumOk, isFalse);
  });

  test('re-assembles a frame split over notifications', () {
    final a = FrameAssembler();
    expect(a.add(b('ABB0028F5C28028F5C28')), isNull);
    expect(a.add(b('02010200000055C1C5FF')), isNull);
    final f = a.add(b('C966B0'))!;
    expect(f.no, 'B0');
    expect(f.checksumOk, isTrue);
    expect(a.add(b('ABB700000432')), isNull);
    expect(a.add(b('81'))!.content, '00000432');
  });
}
