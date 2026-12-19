// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- the check of a board's answer to the app's challenge, against the vectors the board passes too
// (test/fixtures/usb_link_proof.json): each vector's proof is verified; another id is another board; the scanned id
// with a wrong proof, an answer to another challenge, another installation or another secret is refused. The answer is
// read from its frame's JSON or is none. This device's waits are kept whole, and a value out of range is refused.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:deskilo/core/devices/board_proof.dart';
import 'package:deskilo/core/devices/data/usb_link_proof.dart';
import 'package:deskilo/core/devices/pairing_waits.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _unhex(String h) => [for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];

void main() {
  final fixture = jsonDecode(File('test/fixtures/usb_link_proof.json').readAsStringSync()) as Map<String, Object?>;
  final valid = (fixture['valid']! as List).cast<Map<String, Object?>>();

  test('the challenge agrees with the board: its length lies in what the board answers', () {
    expect(boardChallengeLength, inInclusiveRange(fixture['min_challenge']! as int, fixture['max_challenge']! as int));
    expect(newBoardChallenge(), hasLength(boardChallengeLength));
    expect(newBoardChallenge(Random(1)), isNot(newBoardChallenge(Random(2))), reason: 'one-time: a new value each time');
  });

  for (final v in valid) {
    test('${v['name']}: the board\'s answer is verified, to the byte', () {
      final challenge = _unhex(v['challenge_hex']! as String);
      final answer = boardProofAnswerOf(utf8.encode(v['answer']! as String))!;
      expect(answer.mac, v['mac']);
      expect(
        boardProofMac(challenge: challenge, id: v['id']! as String, host: v['host']! as String, secretHash: v['secret_hash']! as String),
        v['mac'],
      );
      expect(
        verifyBoardProof(
          challenge: challenge,
          answer: answer,
          id: (v['id']! as String).toUpperCase(),
          secretHash: v['secret_hash']! as String,
          installationHost: (v['host']! as String).toUpperCase(),
        ),
        BoardProofVerdict.verified,
        reason: 'ids and hosts compare in any case',
      );
    });
  }

  group('an answer that does not prove the board scanned', () {
    final v = valid.first, other = valid[1];
    final challenge = _unhex(v['challenge_hex']! as String);
    final answer = boardProofAnswerOf(utf8.encode(v['answer']! as String))!;
    BoardProofVerdict check(BoardProofAnswer a, {List<int>? asked, String? hash, String? host, String? id}) => verifyBoardProof(
      challenge: asked ?? challenge,
      answer: a,
      id: id ?? v['id']! as String,
      secretHash: hash ?? v['secret_hash']! as String,
      installationHost: host ?? v['host']! as String,
    );

    test('another id is another board, not a refusal', () {
      expect(check(answer, id: other['id']! as String), BoardProofVerdict.otherBoard);
    });

    test('a wrong proof is refused', () {
      final wrong = BoardProofAnswer(challenge: answer.challenge, id: answer.id, host: answer.host, mac: 'ff' * 32);
      expect(check(wrong), BoardProofVerdict.refused);
    });

    test('the board of another secret is refused', () {
      expect(check(answer, hash: other['secret_hash']! as String), BoardProofVerdict.refused);
    });

    test('an answer to an earlier challenge (stale) is refused, its proof right or not', () {
      expect(check(answer, asked: [...challenge.reversed]), BoardProofVerdict.refused);
    });

    test("a board set up for another installation is refused, even proving the hash", () {
      final elsewhere = BoardProofAnswer(
        challenge: answer.challenge,
        id: answer.id,
        host: 'other.example.org',
        mac: boardProofMac(challenge: challenge, id: answer.id, host: 'other.example.org', secretHash: v['secret_hash']! as String),
      );
      expect(check(elsewhere), BoardProofVerdict.refused);
    });

    test('a QR whose hash is not one is refused', () {
      expect(check(answer, hash: 'AB12'), BoardProofVerdict.refused);
    });
  });

  test('a proof frame that is not JSON, not an object or misses a field is no answer', () {
    expect(boardProofAnswerOf([0xff, 0xfe]), isNull);
    expect(boardProofAnswerOf(utf8.encode('[1]')), isNull);
    expect(boardProofAnswerOf(utf8.encode('{"c":"00","id":"x","host":"h"}')), isNull);
    expect(boardProofAnswerOf(utf8.encode('{"c":1,"id":"x","host":"h","mac":"m"}')), isNull);
  });

  group("this device's waits", () {
    test('kept whole; a value missing or out of range reads as its default', () {
      const w = PairingWaits(handshakeSeconds: 7, reachSeconds: 8, claimSeconds: 300);
      expect(PairingWaits.fromJson(w.toJson()), w);
      expect(PairingWaits.fromJson({'handshake_s': 1, 'claim_s': 99999}), const PairingWaits());
      expect(PairingWaits.fromJson('not a map'), const PairingWaits());
      expect(w.handshake, const Duration(seconds: 7));
    });

    test('each wait is a whole number of seconds within the range, or the waits are refused', () {
      Map<PairingWait, String> values(String claim) => {PairingWait.handshake: '9', PairingWait.reach: '12', PairingWait.claim: claim};
      expect(PairingWaits.parse(values(' 60 ')), const PairingWaits(handshakeSeconds: 9, reachSeconds: 12, claimSeconds: 60));
      for (final bad in ['', 'x', '2', '${PairingWaits.maxSeconds + 1}', '1.5']) {
        expect(PairingWaits.parse(values(bad)), isNull, reason: bad);
        expect(PairingWaits.fits(bad), isFalse, reason: bad);
      }
      expect(PairingWaits.fits('${PairingWaits.minSeconds}'), isTrue);
    });

    test('an in-memory store keeps what it is given', () async {
      final store = InMemoryPairingWaitsStore();
      expect(await store.read(), const PairingWaits());
      await store.write(const PairingWaits(claimSeconds: 30));
      expect((await store.read()).claimSeconds, 30);
    });
  });
}
