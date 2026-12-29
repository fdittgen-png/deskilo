// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of the move of a business reads in the Demo: a made-up new server that answers as itself, its line in the form, and
// no account to ask a second factor of.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/mcp/providers/business_move_providers.dart';
import 'data/business_move_repository.dart';

/// The move of a business in the Demo.
List<Override> demoMoveOverrides() => [
  businessMoveRepositoryProvider.overrideWithValue(FakeBusinessMoveRepository()),
  installationAtProvider.overrideWithValue((_) async => demoNewServer),
  // the businesses of the Demo have names for numbers, which no server would take: the line carries an invented one
  offeredPlaceLineProvider.overrideWithValue((_) => demoPlaceLine('0d9c7a44-2b63-4e19-8c5d-6a7e21b3f402')),
  moveAsksSecondFactorProvider.overrideWithValue(false),
];
