// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the rights of the business that is open are known. Every redirect that may refuse a page asks here and nowhere
// else: until the answer is there nobody is refused, the address stays, and the page waits (page_waits.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

import '../core/backend/context_client_providers.dart' show selectedWorkspaceHostProvider;
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_roles_providers.dart';

/// What is read of the person's rights in the open business. [business]: the business, its functions and the person's
/// own membership; enough to open a page to whoever these alone admit. [whole]: also what the roles add; only then a page
/// is refused. [error]: why the part still missing could not be read.
typedef OpenRights = ({bool business, bool whole, Object? error});

/// The one answer to "are the rights of the open business known". What is left of the business before does not count.
final openRightsProvider = Provider<OpenRights>((ref) {
  final business = ref.watch(currentWorkspaceProvider);
  final member = ref.watch(myMemberProvider);
  final functions = ref.watch(enabledFeaturesProvider);
  if (!_isOpenOne(ref, business)) return _missing([business]);
  final open = business.value;
  // Nobody is in a business: there is nothing to wait for.
  if (open == null) return (business: true, whole: true, error: null);
  // The membership names its business, so one read again for the same business still counts; the functions do not name it,
  // and follow the business at once.
  final me = member.value;
  final memberRead = me == null ? _settled(member) : me.workspaceId == open.id || _settled(member);
  final functionsRead = functions.hasValue && (business.isLoading || !functions.isReloading);
  if (!memberRead || !functionsRead) return _missing([member, functions]);
  final roles = ref.watch(workspaceRolesProvider);
  final holders = ref.watch(workspaceRoleAssignmentsProvider);
  if (_settled(roles) && _settled(holders)) return (business: true, whole: true, error: null);
  return (business: true, whole: false, error: _missing([roles, holders]).error);
});

/// Reads again whatever of the rights could not be read.
void readRightsAgain(WidgetRef ref) {
  void again(ProviderBase<AsyncValue<Object?>> read) {
    // #4414 kept: what to read again, not a view
    if (ref.read(read).hasError) ref.invalidate(read);
  }

  again(myWorkspacesProvider);
  again(currentWorkspaceProvider);
  again(myMemberProvider);
  again(workspaceRolesProvider);
  again(workspaceRoleAssignmentsProvider);
}

/// Whether [read] holds the answer to what is asked now: neither one of before nor a failure.
// #4414 kept: whether a redirect may decide, not a view
bool _settled(AsyncValue<Object?> read) => read.hasValue && !read.isReloading && !read.hasError;

/// Nothing is known yet, for the first error among [reads] or because they still run.
OpenRights _missing(List<AsyncValue<Object?>> reads) =>
    (business: false, whole: false, error: reads.map((read) => read.error).nonNulls.firstOrNull);

/// Whether [business] is the one the person chose. An edit of its row reads it again and leaves it the same; after a
/// change of business the one of before stays its value until the chosen one is read.
bool _isOpenOne(Ref ref, AsyncValue<Object?> business) {
  if (!business.hasValue) return false;
  // #4414 kept: whether the value is of the business chosen, not a view
  if (!business.isLoading && !business.hasError) return true;
  final shown = ref.read(currentWorkspaceProvider).value?.id;
  if (shown == null) return false;
  final connected = ref.watch(selectedWorkspaceHostProvider)?.workspaceId;
  if (connected != null) return connected == shown;
  final chosen = ref.watch(activeWorkspaceIdProvider).value;
  final listed = ref.watch(myWorkspacesProvider).value ?? const []; // empty-ok: a list not read names no other business
  // A choice that is no longer in the list opens the first business, as [currentWorkspaceProvider] does.
  return chosen == shown || !listed.any((one) => one.id == chosen);
}
