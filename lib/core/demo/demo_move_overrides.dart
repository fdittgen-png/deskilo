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
  offeredPlaceLineProvider.overrideWithValue(demoPlaceLine),
  moveAsksSecondFactorProvider.overrideWithValue(false),
];
