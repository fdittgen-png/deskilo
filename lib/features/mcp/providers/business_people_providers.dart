// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people of a business that moved. On the old server a person reads the own code, on the new one they confirm with it, and the
// owner reads there who has come. A code goes from the server to the page and back: nothing here keeps it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_settings.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/application/pending_invitation.dart';
import '../../workspace/domain/business_move.dart';
import '../../workspace/domain/business_move_people.dart';
import 'business_move_providers.dart';

/// Reads the own code of the person for a business, when they ask for it. While the app is filmed it is an invented one.
final readMoveCodeProvider = Provider<Future<String> Function(String workspaceId)>(
  (ref) => (workspaceId) async {
    final code = await ref.read(businessMoveRepositoryProvider).code(workspaceId);
    return ref.read(recordingPrivacyProvider) ? recordingReference(code) : code;
  },
);

/// Whether the server at the address of a moved business is the one it went to. Nobody is sent to another one.
final newServerIsTrueProvider = Provider<Future<bool> Function(BusinessMoved moved)>(
  (ref) => (moved) async => await ref.read(installationAtProvider)(BackendEndpoint(moved.address, moved.key)) == moved.server,
);

/// Remembers for an hour that the person goes to the new server of a business, so that it opens on the page for the code.
final keepWayToNewServerProvider = Provider<Future<void> Function(BusinessMoved moved)>(
  (ref) => (moved) => ref.read(pendingInvitationsProvider).keepMoved(BackendEndpoint(moved.address, moved.key)),
);

/// Gives the code of the old server to this one.
final confirmMoveCodeProvider = Provider<Future<MoveAnswer> Function(String code)>(
  (ref) => (code) => ref.read(businessMoveRepositoryProvider).confirm(code),
);

/// Who of the business has come; null when it did not come from another server, or when this server keeps no such list.
final businessMovePeopleProvider = FutureProvider.autoDispose.family<MovedPeople?, String>(
  (ref, workspaceId) async {
    final filmed = ref.watch(recordingPrivacyProvider);
    final repository = ref.watch(businessMoveRepositoryProvider);
    try {
      final people = await repository.people(workspaceId);
      if (!filmed || people == null) return people;
      // what an owner wrote about somebody is not filmed
      return MovedPeople([for (final p in people.people) p.named(recordingName(p.memberId, p.name))]);
    } on Object catch (error, st) {
      if (serverErrorCode(error) != PgCode.pgrstFunctionNotFound) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'this server does not tell who has come', error: error, stackTrace: st);
      return null;
    }
  },
  retry: (_, _) => null,
  name: 'businessMovePeopleProvider',
);

/// Reads once more who has come.
final readMovePeopleAgainProvider = Provider<void Function(String workspaceId)>(
  (ref) => (workspaceId) => ref.invalidate(businessMovePeopleProvider(workspaceId)),
);

/// Makes a code of the owner for one member record. While the app is filmed it is an invented one.
final makeOwnerCodeProvider = Provider<Future<OwnerCode> Function(String workspaceId, String memberId)>(
  (ref) => (workspaceId, memberId) async {
    final made = await ref.read(businessMoveRepositoryProvider).ownerCode(workspaceId, memberId);
    return ref.read(recordingPrivacyProvider) ? OwnerCode(recordingReference(made.code), made.until) : made;
  },
);

/// Ends the membership a wrong person took, with the reason of the owner.
final endMovedMembershipProvider = Provider<Future<void> Function(String workspaceId, String memberId, String reason)>(
  (ref) => (workspaceId, memberId, reason) => ref.read(businessMoveRepositoryProvider).endMembership(workspaceId, memberId, reason),
);

/// The businesses that ended a membership of the signed-in person after a move. Nothing when this server cannot say it: the notice is
/// no reason to hold up a page.
final endedAccessProvider = FutureProvider.autoDispose<List<String>>(
  (ref) async {
    try {
      return await ref.watch(businessMoveRepositoryProvider).endedAccess();
    } on Object catch (error, st) {
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'ended memberships not read', error: error, stackTrace: st);
      return const [];
    }
  },
  retry: (_, _) => null,
  name: 'endedAccessProvider',
);
