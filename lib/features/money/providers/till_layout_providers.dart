// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/till_layout.dart';
import '../domain/till_layout_hold.dart';
import '../domain/till_layout_port.dart';

/// #4448 -- where the till layouts live. The app wires the live one (`tillLayoutPortFromApp`); the Demo and the tests
/// replace it.
final tillLayoutPortProvider = Provider<TillLayoutPort>((ref) => throw UnimplementedError('the till layout port is wired by the app'));

/// The newest published layout of a till; null keeps the generated keys. Read again when a sale closes; the till shows it only once its
/// device takes it (tillLayoutHoldsProvider), so an open sale never sees it change.
final tillPublishedLayoutProvider = FutureProvider.autoDispose.family<TillLayout?, ({String workspaceId, String tillId})>(
  (ref, k) => ref.watch(tillLayoutPortProvider).published(k.workspaceId, k.tillId),
  retry: (_, _) => null,
  name: 'tillPublishedLayoutProvider',
);

/// Whether till layouts are on in the open business. The app wires it from the business's features
/// (`tillLayoutsOnFromApp`), so the till reads it without reaching into the workspace.
final tillLayoutsOnProvider = Provider<bool>((ref) => false);

/// Whether the person may lay out the tills: the right, where till layouts are on. Wired by the app (`mayLayOutTillsFromApp`).
final mayLayOutTillsProvider = Provider<bool>((ref) => false);

/// #4448 (part B) -- the layout each till of this device shows, by till: taken the first time the till reads one, and again only when the
/// person at the till loads the newer published one (offered while no sale is open).
class TillLayoutHolds extends Notifier<Map<String, TillLayoutHold>> {
  @override
  Map<String, TillLayoutHold> build() => const {};

  /// [tillId] shows [layout] from now on (null: the generated keys).
  void take(String tillId, TillLayout? layout) => state = {...state, tillId: TillLayoutHold(taken: true, layout: layout)};
}

final tillLayoutHoldsProvider = NotifierProvider<TillLayoutHolds, Map<String, TillLayoutHold>>(TillLayoutHolds.new);
