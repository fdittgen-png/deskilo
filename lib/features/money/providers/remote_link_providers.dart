// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the connections with businesses on other servers are read and changed.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/remote_link_commands.dart';
import '../data/supabase_remote_link_repository.dart';
import '../domain/remote_link.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../domain/remote_link.dart';

/// The connections with businesses on other servers; the Demo answers from memory.
final remoteLinkRepositoryProvider = Provider<RemoteLinkRepository>(
  (ref) => SupabaseRemoteLinkRepository(ref.watch(moneyClientProvider)),
);

/// What a person does with them.
final remoteLinkCommandProvider = Provider<RemoteLinkCommands>(
  (ref) => RemoteLinkCommands(ref.watch(remoteLinkRepositoryProvider)),
);

/// Every connection of a business and its open invitations. No silent retry: a refusal is shown, never read as "none".
final remoteLinksProvider = FutureProvider.autoDispose.family<RemoteLinks, String>(
  (ref, workspaceId) => ref.watch(remoteLinkRepositoryProvider).of(workspaceId),
  retry: (_, _) => null,
  name: 'remoteLinksProvider',
);
