// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 — the readable pairing code against the shared table (test/fixtures/device_pairing_codes.json), the same table
// the board's host tests read: each case encodes to its code and reads back, each typo is refused for its reason, a code
// typed in lower case with spaces reads as the code; a board's QR reads whole, and gives the same short id and proof.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/devices/device_code.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_till_board_journey.dart';

const _hash =
    'ab12cd3400000000000000000000000000000000000000000000000000000000';
const _qr =
    'deskilo-device:v1?id=11111111-1111-4111-8111-111111111111&board=ideaspark_st7789_v1&fw=1.0.3&fp=AB12-CD34&h=$_hash';

void main() {
  final table = jsonDecode(
    File('test/fixtures/device_pairing_codes.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('every code of the shared table encodes and reads back (a profile no board carries yet is refused as unknown)', () {
    final codes = (table['codes'] as List).cast<Map<String, dynamic>>();
    expect(codes, isNotEmpty);
    for (final c in codes) {
      final id = int.parse(c['short_id'] as String, radix: 16);
      expect(
        readableDeviceCode(id, c['profile'] as int, c['proof'] as int),
        c['code'],
      );
      final read = readDeviceCode(c['code'] as String);
      if (c['profile'] as int >= BoardProfile.values.length) {
        // a profile no board of today carries: the code is sound, the board unknown to this app
        expect(
          (read as DeviceCodeRefused).reason,
          DeviceCodeRefusal.profile,
          reason: c['code'] as String,
        );
        continue;
      }
      expect(read, isA<DeviceCodeOk>(), reason: c['code'] as String);
      final code = (read as DeviceCodeOk).code;
      expect(code.shortId, (c['short_id'] as String).toUpperCase());
      expect(code.profile, BoardProfile.values[c['profile'] as int]);
      expect(code.proof, c['proof']);
    }
  });

  test('every typo of the shared table is refused for its reason', () {
    const reasons = {
      'check': DeviceCodeRefusal.check,
      'alphabet': DeviceCodeRefusal.alphabet,
      'length': DeviceCodeRefusal.length,
    };
    for (final c in (table['refused'] as List).cast<Map<String, dynamic>>()) {
      final read = readDeviceCode(c['code'] as String);
      expect(read, isA<DeviceCodeRefused>(), reason: c['code'] as String);
      expect(
        (read as DeviceCodeRefused).reason,
        reasons[c['reason']],
        reason: c['code'] as String,
      );
    }
  });

  test('typed in lower case with spaces, a code reads as itself', () {
    for (final c in (table['lenient'] as List).cast<Map<String, dynamic>>()) {
      final a = readDeviceCode(c['typed'] as String),
          b = readDeviceCode(c['code'] as String);
      expect(a, isA<DeviceCodeOk>());
      expect(
        (a as DeviceCodeOk).code.shortId,
        (b as DeviceCodeOk).code.shortId,
      );
      expect(a.code.proof, b.code.proof);
    }
  });

  test("a board's QR reads whole, and agrees with its readable code", () {
    final read = readDeviceCode(_qr);
    final code = (read as DeviceCodeOk).code;
    expect(code.id, '11111111-1111-4111-8111-111111111111');
    expect(code.profile, BoardProfile.ideaspark);
    expect(code.fingerprintShown, 'AB12-CD34');
    expect(code.firmware, '1.0.3');
    expect(code.secretHash, _hash);
    expect(code.connectable, isTrue);
    // the board's own host test pins this code for this identity (board_logic_test.c)
    final typed = (readDeviceCode('3DNGP-UN9CG') as DeviceCodeOk).code;
    expect(typed.shortId, code.shortId);
    expect(typed.profile, code.profile);
    expect(typed.proof, code.proof);
    expect(typed.fingerprintShown, 'AB');
  });

  test('a QR of another app, or of a board this app does not know, is refused', () {
    expect(
      (readDeviceCode('https://example.org') as DeviceCodeRefused).reason,
      DeviceCodeRefusal.length,
    );
    const other =
        'deskilo-device:v1?id=11111111-1111-4111-8111-111111111111&board=other_v9&fp=AB12-CD34';
    expect(
      (readDeviceCode(other) as DeviceCodeRefused).reason,
      DeviceCodeRefusal.profile,
    );
  });

  // #4675 -- profile 3, the readable code's last value, is the CrowPanel P4 (board.h BOARD_PROFILE_CODE 3)
  test(
    'a readable code of profile 3 is the CrowPanel P4, its 1024 x 600 glass',
    () {
      final read = readDeviceCode(readableDeviceCode(0x1234, 3, 0));
      expect(read, isA<DeviceCodeOk>());
      final code = (read as DeviceCodeOk).code;
      expect(code.profile, BoardProfile.crowpanelP4);
      expect(
        (code.profile.key, code.profile.screenWidth, code.profile.screenHeight),
        ('elecrow_p4_101_v1', 1024, 600),
      );
      expect(
        BoardProfile.values,
        hasLength(4),
        reason:
            'two bits hold four profiles: a fifth board widens the code first',
      );
    },
  );

  test("the secret's hash in a QR must give the fingerprint the QR shows; without one the board is read but not connectable", () {
    final other = _qr.replaceFirst('h=ab12cd34', 'h=ab12cd35');
    expect(
      (readDeviceCode(other) as DeviceCodeRefused).reason,
      DeviceCodeRefusal.check,
    );
    expect(
      (readDeviceCode(
        _qr.replaceFirst(_hash, _hash.toUpperCase()),
      ) as DeviceCodeRefused).reason,
      DeviceCodeRefusal.check,
    );
    expect(
      (readDeviceCode(
        _qr.replaceFirst(_hash, _hash.substring(1)),
      ) as DeviceCodeRefused).reason,
      DeviceCodeRefusal.check,
    );
    final older = (readDeviceCode(
      _qr.replaceFirst('&h=$_hash', ''),
    ) as DeviceCodeOk).code;
    expect(older.secretHash, isNull);
    expect(
      older.connectable,
      isFalse,
      reason: "an older firmware's QR names no hash: such a board needs the new firmware",
    );
    expect(
      (readDeviceCode('3DNGP-UN9CG') as DeviceCodeOk).code.connectable,
      isFalse,
      reason: 'a typed code names no id',
    );
  });

  test('#4734 a board without a touchscreen names its QR\'s one-time value and connects itself; one with a touchscreen types its code', () {
    const nonce = '0123456789abcdef0123456789abcdef';
    final self = (readDeviceCode('$_qr&n=$nonce') as DeviceCodeOk).code;
    expect((self.offerNonce, self.connectsItself), (nonce, true));
    expect(
      (readDeviceCode('$_qr&n=0123') as DeviceCodeRefused).reason,
      DeviceCodeRefusal.check,
      reason: 'a value of another form',
    );
    expect(
      (readDeviceCode(
        '$_qr&n=${nonce.toUpperCase()}',
      ) as DeviceCodeRefused).reason,
      DeviceCodeRefusal.check,
    );
    expect(
      (readDeviceCode(_qr) as DeviceCodeOk).code.connectsItself,
      isFalse,
      reason: 'no value: its code is typed or sent',
    );
    final touch = (readDeviceCode(
      '${_qr.replaceFirst('ideaspark_st7789_v1', 'lcdwiki_e32r40t_v1')}&n=$nonce',
    ) as DeviceCodeOk).code;
    expect(
      touch.connectsItself,
      isFalse,
      reason: 'a board with a touchscreen types its code',
    );
    expect(BoardProfile.ideaspark.hasTouch, isFalse);
    expect(BoardProfile.e32r40t.hasTouch, isTrue);
  });
}
