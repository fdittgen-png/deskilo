// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/messenger.dart';
import 'messenger_providers.dart';

/// The source that names this server to the per-server providers below.
const thisServerSource = '';

/// The accounts I blocked on the server [source] ([thisServerSource] for
/// this one).
final myBlocksProvider = FutureProvider.autoDispose
    .family<List<BlockedAccount>, String>(
  (ref, source) =>
      ref.watch(messengerActionsProvider(source: source)).myBlocks(),
  name: 'myBlocksProvider',
);

/// The first messages from outside my reachability that wait for my answer
/// on this server (0388).
final messageRequestsProvider = FutureProvider.autoDispose<List<MessageRequest>>(
  (ref) => ref.watch(messengerActionsProvider()).myMessageRequests(),
  name: 'messageRequestsProvider',
);
