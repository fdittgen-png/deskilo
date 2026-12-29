// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The move of a business in the Demo and in tests: a made-up new server that answers as itself, its line in the form, a yes that is
// kept as long as the visit, and no account to ask a second factor of.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart';

import '../features/mcp/providers/business_move_providers.dart';
import '../features/workspace/domain/business_move.dart';

/// The line the made-up new server of the Demo gave out for the business [business].
@visibleForTesting
String demoPlaceLine(String business) =>
    '{"format": 1, "place": "7a1d5c60-3b2e-4f7a-9c18-52d0e6b4a901", "business": "$business", '
    '"server": "$demoNewServer", "address": "https://new-server.example.com", '
    '"key": "sb_publishable_demo0new0server0only000", '
    '"name": "Nordlicht Server", "country": "DE", "hand_back": "${'0' * 64}"}';

/// The installation id of the made-up new server.
@visibleForTesting
const demoNewServer = 'c4b8e2f0-6d13-4a95-8e27-1f9a0b3c5d72';

/// Keeps the yes in memory. It never lets a business go: that is a step of the operator's tool.
@visibleForTesting
class FakeBusinessMoveRepository implements BusinessMoveRepository {
  FakeBusinessMoveRepository({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// How far the move is.
  BusinessMove current = BusinessMove.none;

  @override
  Future<BusinessMove> move(String workspaceId) async => current;

  /// Where the business is once it has moved; null while it is here.
  BusinessMoved? gone;

  /// What reading where it is fails with; null when it is read.
  Exception? unread;

  @override
  Future<BusinessMoved?> moved(String workspaceId) async => unread == null ? gone : throw unread!;

  @override
  Future<void> agree(String workspaceId, NewServerPlace place) async {
    current = BusinessMove(agreedAt: _now(), name: place.name, address: place.address, country: place.country);
  }
}

/// The move of a business in the Demo.
List<Override> demoMoveOverrides() => [
  businessMoveRepositoryProvider.overrideWithValue(FakeBusinessMoveRepository()),
  installationAtProvider.overrideWithValue((_) async => demoNewServer),
  // the businesses of the Demo have names for numbers, which no server would take: the line carries an invented one
  offeredPlaceLineProvider.overrideWithValue((_) => demoPlaceLine('0d9c7a44-2b63-4e19-8c5d-6a7e21b3f402')),
  moveAsksSecondFactorProvider.overrideWithValue(false),
];
