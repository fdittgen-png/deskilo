// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two sides of a business: the test side and the real one share a pair, whatever is switched on.
import 'workspace.dart';

/// The other side of the pair [side] is one of, as far as it is among [all]; null for a business of its own.
Workspace? otherSideOf(Workspace side, Iterable<Workspace> all) =>
    side.pairId.isEmpty
    ? null
    : all.where((w) => w.pairId == side.pairId && w.id != side.id).firstOrNull;
