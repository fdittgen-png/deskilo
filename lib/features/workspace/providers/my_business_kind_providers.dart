// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the kind each of my businesses set, for Me to name it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_my_business_kinds.dart';
import '../domain/known_business_kind.dart';
import '../domain/my_business_kinds.dart';
import 'business_kind_providers.dart';
import 'workspace_providers.dart';

final myBusinessKindsReaderProvider = Provider<MyBusinessKindsReader>(
  (ref) => SupabaseMyBusinessKinds(ref.watch(selectedWorkspaceClientProvider)),
);

/// The kind code of each business of mine that set one, by workspace id. A
/// failed read is an error the page leaves unsaid (a kind is a label, not
/// something the page depends on); it is never read as "no business".
final myBusinessKindsProvider = FutureProvider.autoDispose<Map<String, String>>(
  (ref) => ref.watch(myBusinessKindsReaderProvider).read(),
  retry: (_, _) => null,
  name: 'myBusinessKindsProvider',
);

/// #3641 -- the way of offering a session the kind of business [workspaceId] proposes first
/// ([KnownBusinessKind.firstSessionOffer]); null while its kind is unread, unset, unknown or proposes none.
final kindFirstSessionOfferProvider = Provider.autoDispose.family<String?, String>(
  (ref, workspaceId) =>
      KnownBusinessKind.fromCode(ref.watch(myBusinessKindsProvider).value?[workspaceId])?.firstSessionOffer,
);

/// Whether the business on the screen says it is an association; false while its kind is unread.
final businessIsAssociationProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(businessProfileProvider).value?.kind == KnownBusinessKind.association.code,
  name: 'businessIsAssociationProvider',
);
