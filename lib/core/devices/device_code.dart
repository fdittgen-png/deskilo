// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:meta/meta.dart' show immutable;

/// #4906 -- how a board reaches its network: put on Wi-Fi from the app over its setup link (#4466); put on Wi-Fi only by
/// the setup tool over its USB cable; or no Wi-Fi at all, connected over USB through the app on the computer it is
/// plugged into ([usbHost], being built: no connection code is given to it until then).
enum BoardNetworkSetup { app, usbTool, usbHost }

/// #4466 — the till boards this app knows, in the order of the profile number the readable code carries (the board's
/// `BOARD_PROFILE_CODE`, firmware/till/main/board.h).
enum BoardProfile {
  e32r40t('lcdwiki_e32r40t_v1', 'LCDwiki E32R40T', 480, 320),
  // #4734 -- no touchscreen: it connects itself once its owner pressed Connect
  ideaspark('ideaspark_st7789_v1', 'ideaspark ST7789', 170, 320, hasTouch: false),
  // #4474 -- the 2.8 in board (ESP32-32E, ILI9341)
  e32r28t('lcdwiki_e32r28t_v1', 'LCDwiki E32R28T', 320, 240),
  // #4675 -- the 10.1 in Elecrow CrowPanel Advance (ESP32-P4): the readable code's fourth and last profile value, so a fifth
  // board widens the code first
  // #4906 -- its owner's board has no working Wi-Fi (its ESP32-C6, #4675, is not proven): it connects over USB through
  // the app. A start-up log that proves the C6 turns this into BoardNetworkSetup.usbTool
  crowpanelP4('elecrow_p4_101_v1', 'Elecrow CrowPanel Advance 10.1', 1024, 600, networkSetup: BoardNetworkSetup.usbHost);

  const BoardProfile(
    this.key,
    this.model,
    this.screenWidth,
    this.screenHeight, {
    this.hasTouch = true,
    this.networkSetup = BoardNetworkSetup.app,
  });

  /// The profile's name in the QR (`board=`).
  final String key;

  /// The board's model, as printed on it.
  final String model;

  /// #4600 -- its screen as the firmware holds it, in pixels (`BOARD_LCD_W` x `BOARD_LCD_H`, board.h): wide or tall.
  final int screenWidth, screenHeight;

  /// #4906 -- how it reaches its network. [BoardNetworkSetup.usbTool]: a code is claimed only by a board the setup tool
  /// already put on its network, so Devices says so before it gives one. [BoardNetworkSetup.usbHost]: no code is given.
  final BoardNetworkSetup networkSetup;

  /// #4734 -- whether a connection code can be typed on the board (`BOARD_HAS_TOUCH`); a board without a touchscreen
  /// claims the code by itself.
  final bool hasTouch;
}

/// Why a scanned or typed code is not a board's code.
enum DeviceCodeRefusal {
  /// Not a board's QR, and not 10 symbols.
  length,

  /// A symbol a code never holds (0, O, 1, I, L or another sign).
  alphabet,

  /// The check symbol disagrees: a symbol typed wrong, or two swapped.
  check,

  /// A board of a kind this app does not know yet.
  profile,
}

/// What a board's code says. The QR carries the whole id and fingerprint and (#4454) the SHA-256 of the board's secret,
/// which the code that connects the board is bound to; the readable code the id's first 8 hex digits and the
/// fingerprint's first 10 bits (its [proof]).
@immutable
class DeviceCode {
  const DeviceCode({
    required this.shortId,
    required this.profile,
    required this.proof,
    this.id,
    this.fingerprint,
    this.firmware,
    this.secretHash,
    this.offerNonce,
  });

  /// The first 8 hex digits of the board's id, upper case.
  final String shortId;
  final BoardProfile profile;
  final int proof;

  /// From the QR only.
  final String? id, fingerprint, firmware;

  /// From the QR of a board whose firmware names it (#4454): the SHA-256 of its secret, lower-case hex. Null for an
  /// older firmware's QR and for a typed code: such a board cannot be connected until it shows a newer QR.
  final String? secretHash;

  /// #4734 -- from the QR of a board without a touchscreen: the one-time value it shows now (32 lower-case hex). The
  /// code made from this QR names it, and the board claims that code by itself.
  final String? offerNonce;

  /// Whether this code names everything a connection code is made for.
  bool get connectable => id != null && secretHash != null;

  /// #4734 -- whether the board connects itself once the owner pressed Connect (no code is typed on it). #5124: any board
  /// whose QR names a one-time value does: one without a touchscreen, and a touch board set to `auto`; a touch board set
  /// to a use of its own shows no such value, and its code is typed on it.
  bool get connectsItself => connectable && offerNonce != null;

  /// The fingerprint to compare with the board's screen: whole from the QR; from a typed code its first two digits.
  String get fingerprintShown => fingerprint ?? (proof >> 2).toRadixString(16).toUpperCase().padLeft(2, '0');
}

/// A code read, or why it is refused.
sealed class DeviceCodeRead {
  const DeviceCodeRead();
}

final class DeviceCodeOk extends DeviceCodeRead {
  const DeviceCodeOk(this.code);
  final DeviceCode code;
}

final class DeviceCodeRefused extends DeviceCodeRead {
  const DeviceCodeRefused(this.reason);
  final DeviceCodeRefusal reason;
}

const _alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
const _base = 31, _data = 9;
const _qrPrefix = 'deskilo-device:';

// The code's value is short id × 4096 + profile × 1024 + proof: arithmetic, not shifts, because the web build's
// bitwise operators cut at 32 bits.
const _proofSpace = 1024, _codeSpace = 17592186044416; // 2^10, 2^44

/// Reads a board's QR text (`deskilo-device:v1?id=…&board=…&fw=…&fp=…`) or its readable code (`XXXXX-XXXXX`, any
/// case, spaces and dashes ignored).
DeviceCodeRead readDeviceCode(String text) {
  final t = text.trim();
  return t.startsWith(_qrPrefix) ? _readQr(t) : _readTyped(t);
}

DeviceCodeRead _readQr(String t) {
  final query = Uri.tryParse(t)?.queryParameters ?? const <String, String>{};
  String? q(String name) => query[name];
  final id = q('id') ?? '', fp = q('fp') ?? '';
  if (!RegExp(r'^[0-9a-fA-F]{8}-').hasMatch(id) || !RegExp(r'^[0-9A-F]{4}-[0-9A-F]{4}$').hasMatch(fp)) {
    return const DeviceCodeRefused(DeviceCodeRefusal.length);
  }
  final profile = BoardProfile.values.where((p) => p.key == q('board')).firstOrNull;
  if (profile == null) return const DeviceCodeRefused(DeviceCodeRefusal.profile);
  final proof = (int.parse(fp.substring(0, 2), radix: 16) << 2) | (int.parse(fp.substring(2, 4), radix: 16) >> 6);
  // the secret's hash, when the QR names it, must give the fingerprint the QR shows
  final hash = q('h');
  if (hash != null &&
      (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
          '${hash.substring(0, 4)}-${hash.substring(4, 8)}'.toUpperCase() != fp)) {
    return const DeviceCodeRefused(DeviceCodeRefusal.check);
  }
  // #4734 -- the one-time value of a board without a touchscreen, when its QR names one
  final nonce = q('n');
  if (nonce != null && !RegExp(r'^[0-9a-f]{32}$').hasMatch(nonce)) return const DeviceCodeRefused(DeviceCodeRefusal.check);
  return DeviceCodeOk(DeviceCode(
    shortId: id.substring(0, 8).toUpperCase(),
    profile: profile,
    proof: proof,
    id: id.toLowerCase(),
    fingerprint: fp,
    firmware: q('fw'),
    secretHash: hash,
    offerNonce: nonce,
  ));
}

DeviceCodeRead _readTyped(String t) {
  final s = t.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  if (s.length != _data + 1) return const DeviceCodeRefused(DeviceCodeRefusal.length);
  final digits = [for (final c in s.split('')) _alphabet.indexOf(c)];
  if (digits.contains(-1)) return const DeviceCodeRefused(DeviceCodeRefusal.alphabet);
  if (_check(digits.sublist(0, _data)) != digits[_data]) return const DeviceCodeRefused(DeviceCodeRefusal.check);
  var v = 0;
  for (final d in digits.take(_data)) {
    v = v * _base + d;
  }
  // 31^9 is about 2^44.6: a value beyond the 44 bits a code holds was never made by a board
  if (v >= _codeSpace) return const DeviceCodeRefused(DeviceCodeRefusal.check);
  final profileNo = (v ~/ _proofSpace) % 4;
  if (profileNo >= BoardProfile.values.length) return const DeviceCodeRefused(DeviceCodeRefusal.profile);
  return DeviceCodeOk(DeviceCode(
    shortId: (v ~/ (_proofSpace * 4)).toRadixString(16).toUpperCase().padLeft(8, '0'),
    profile: BoardProfile.values[profileNo],
    proof: v % _proofSpace,
  ));
}

/// The position-weighted sum of the data symbols, mod 31 (the board's `check_of`, readable_code.c).
int _check(List<int> digits) {
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    sum += (i + 1) * digits[i];
  }
  return sum % _base;
}
