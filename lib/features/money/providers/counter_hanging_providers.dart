// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/counter_hanging.dart';

/// The paid sales without a receipt on the server. The app wires the live one (`counterHangingPortFromApp`); the Demo and
/// the tests replace it.
final counterHangingPortProvider = Provider<CounterHangingPort>((ref) => throw UnimplementedError('the paid sales port is wired by the app'));

/// The sales the card paid that have no receipt, with both ways out: read again after every act on a receipt.
final counterHangingProvider = FutureProvider.autoDispose.family<List<HangingSale>, String>(
  (ref, workspaceId) => ref.watch(counterHangingPortProvider).hanging(workspaceId),
  retry: (_, _) => null,
  name: 'counterHangingProvider',
);
