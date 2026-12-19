// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- the check that the board on a cable of this computer is the board whose QR was scanned, before any code is
// given for it. The app sends a one-time challenge over the link; the board answers with its id, the host its streams go
// to, the challenge, and HMAC-SHA256 over "deskilo-usb-proof-v1\n<challenge hex>\n<id>\n<host>", keyed with the 32 bytes
// of the SHA-256 of its secret: the hash its QR carries (firmware/till/main/usb_link_proof.c). The answer is accepted
// only for the challenge just sent, the QR's id and hash, and the installation this app is signed in to;
// test/fixtures/usb_link_proof.json holds the vectors both sides pass. Pure Dart.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart' show immutable, visibleForTesting;

/// The bytes of a challenge: a one-time value from the platform's secure random source.
@visibleForTesting
const int boardChallengeLength = 32;

/// The board's answer to a challenge, as it said it (unchecked).
@immutable
class BoardProofAnswer {
  const BoardProofAnswer({required this.challenge, required this.id, required this.host, required this.mac});

  /// The challenge answered, lower-case hex.
  final String challenge;

  /// The board's id and the host of the installation its streams go to, as it says them.
  final String id, host;

  /// HMAC-SHA256 of the proof's message, lower-case hex.
  final String mac;
}

/// What the check of an answer found.
enum BoardProofVerdict {
  /// The board of the QR, on its way to this app's installation.
  verified,

  /// Another board (another id): not the one scanned.
  otherBoard,

  /// The QR's id, but the proof fails, or its streams go to another installation: refused.
  refused,
}

/// A new challenge from [random] (the platform's secure source when null).
Uint8List newBoardChallenge([Random? random]) {
  final r = random ?? Random.secure();
  return Uint8List.fromList([for (var i = 0; i < boardChallengeLength; i++) r.nextInt(256)]);
}

String _hex(List<int> bytes) => [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

/// HMAC-SHA256 of the proof's message, lower-case hex, keyed with [secretHash] (64 lower-case hex).
@visibleForTesting
String boardProofMac({required List<int> challenge, required String id, required String host, required String secretHash}) {
  final key = [for (var i = 0; i < 64; i += 2) int.parse(secretHash.substring(i, i + 2), radix: 16)];
  final message = utf8.encode('deskilo-usb-proof-v1\n${_hex(challenge)}\n$id\n$host');
  return Hmac(sha256, key).convert(message).toString();
}

/// Whether [answer] proves the board of the QR ([id], [secretHash]) answered [challenge] and goes to
/// [installationHost]. A board with another id is another board; the same id with a wrong proof, an answer to another
/// challenge or another installation is refused.
BoardProofVerdict verifyBoardProof({
  required List<int> challenge,
  required BoardProofAnswer answer,
  required String id,
  required String secretHash,
  required String installationHost,
}) {
  if (answer.id.toLowerCase() != id.toLowerCase()) return BoardProofVerdict.otherBoard;
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(secretHash)) return BoardProofVerdict.refused;
  if (answer.challenge != _hex(challenge) || answer.host.toLowerCase() != installationHost.toLowerCase()) {
    return BoardProofVerdict.refused;
  }
  final expected = boardProofMac(challenge: challenge, id: answer.id, host: answer.host, secretHash: secretHash);
  return _same(expected, answer.mac.toLowerCase()) ? BoardProofVerdict.verified : BoardProofVerdict.refused;
}

/// Compares in a time that does not depend on where the texts differ.
bool _same(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

/// The challenge as the board echoes it: lower-case hex.
String boardChallengeHex(List<int> challenge) => _hex(challenge);
