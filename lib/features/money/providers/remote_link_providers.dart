// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the connections with businesses on other servers are read and changed.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../application/remote_link_commands.dart';
import '../data/supabase_remote_link_repository.dart';
import '../domain/remote_link.dart';
import 'credit_providers.dart' show moneyClientProvider;
import 'recorded_other_servers.dart';

export '../domain/remote_link.dart';

/// The connections with businesses on other servers; the Demo answers from memory.
final remoteLinkRepositoryProvider = Provider<RemoteLinkRepository>(
  (ref) => SupabaseRemoteLinkRepository(ref.watch(moneyClientProvider)),
);

/// What a person does with them.
final remoteLinkCommandProvider = Provider<RemoteLinkCommands>(
  (ref) => RemoteLinkCommands(
    ref.watch(remoteLinkRepositoryProvider),
    // what a command reads is shown to a person as well
    linksShown: (links) => ref.read(recordingPrivacyProvider) ? recordingRemoteLinks(links) : links,
    openedShown: (opened) => ref.read(recordingPrivacyProvider) ? recordingOpenedInvitation(opened) : opened,
  ),
);

/// Every connection of a business and its open invitations; while the app is filmed the other businesses are invented. No silent retry: a refusal is shown, never read as "none".
final remoteLinksProvider = FutureProvider.autoDispose.family<RemoteLinks, String>(
  (ref, workspaceId) async {
    final filming = ref.watch(recordingPrivacyProvider);
    final links = await ref.watch(remoteLinkRepositoryProvider).of(workspaceId);
    return filming ? recordingRemoteLinks(links) : links;
  },
  retry: (_, _) => null,
  name: 'remoteLinksProvider',
);
