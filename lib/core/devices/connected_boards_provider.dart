// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_board.dart';

/// #4454 -- where the till boards live. The app wires the server's (`tillBoardPortFromApp`); the Demo its own.
final tillBoardPortProvider = Provider<TillBoardPort>((ref) => throw UnimplementedError('the till board port is wired by the app'));

/// #4466, #4454 -- the till boards of the business, waiting for approval or paired: what Settings › Devices lists and
/// the Master data card counts.
final connectedTillBoardsProvider = FutureProvider.autoDispose.family<List<TillBoard>, String>(
  (ref, workspaceId) => ref.watch(tillBoardPortProvider).boards(workspaceId),
  retry: (_, _) => null,
  name: 'connectedTillBoardsProvider',
);

/// #4517 -- the paired boards as whom may sell reads them: which asks for a cashier and who sells on which. The till
/// drawer lists them where till boards are on.
final cashierTillBoardsProvider = FutureProvider.autoDispose.family<List<TillBoard>, String>(
  (ref, workspaceId) => ref.watch(tillBoardPortProvider).cashierBoards(workspaceId),
  retry: (_, _) => null,
  name: 'cashierTillBoardsProvider',
);

/// #4454 -- the business Settings › Devices acts for and whether the person is its owner (who alone connects, approves
/// and removes a board; the server decides anyway). The app wires it from the open business (`deviceScopeFromApp`).
final deviceScopeProvider = Provider<({String? workspaceId, bool owner})>((ref) => (workspaceId: null, owner: false));

/// #5124 -- the codes given on this device and not yet taken, while the app runs, by business and board: connecting the
/// same board again shows its code again instead of asking for another, so a retry never registers it twice. A code past
/// its end is forgotten.
class PendingBoardCodes {
  final _codes = <String, TillBoardCode>{};

  /// The code still valid at [now] for [deviceId] in [workspaceId], or null.
  TillBoardCode? of(String workspaceId, String deviceId, DateTime now) {
    final key = '$workspaceId/${deviceId.toLowerCase()}';
    final code = _codes[key];
    if (code == null || code.expiresAt.isAfter(now)) return code;
    _codes.remove(key);
    return null;
  }

  void keep(String workspaceId, String deviceId, TillBoardCode code) => _codes['$workspaceId/${deviceId.toLowerCase()}'] = code;

  void drop(String workspaceId, String deviceId) => _codes.remove('$workspaceId/${deviceId.toLowerCase()}');
}

final pendingBoardCodesProvider = Provider<PendingBoardCodes>((ref) => PendingBoardCodes());
