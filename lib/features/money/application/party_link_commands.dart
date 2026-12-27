// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- the one door for a teacher's or a supplier's link to its business. A code that cannot be a link
// code is refused here, in the words the server gives a code of no business (nothing is sent); the server decides the
// rest (1108). The refusals are those of the billing customers' links.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/business_link.dart';
import '../domain/party_link.dart';

class PartyLinkCommands {
  const PartyLinkCommands(this._repository);

  final PartyLinkRepository _repository;

  /// The host asks to link [subjectId] to the business whose code was typed.
  Future<CommandOutcome<PartyLink>> request(
    String workspaceId,
    PartyLinkKind kind,
    String subjectId,
    String typedCode,
    String requestId,
  ) {
    final code = billingPartyLinkCodeOf(typedCode);
    if (code == null) {
      return Future.value(
        const CommandRefused(
          Refusal(cause: BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknownBusiness)),
        ),
      );
    }
    return runCommand(
      () => _repository.request(workspaceId, kind, subjectId, code, requestId),
      what: 'party link not asked',
    );
  }

  /// An admin of the business asked confirms or refuses.
  /// [mirror] is the opposite direction, confirmed with the same decision.
  Future<CommandOutcome<MirrorOutcome>> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  }) =>
      runCommand(() => _repository.decide(linkId, accept: accept, mirror: mirror), what: 'party link not answered');

  /// Either side ends a link.
  Future<CommandOutcome<void>> revoke(String linkId) =>
      runCommand(() => _repository.revoke(linkId), what: 'party link not ended');

  /// #4690 step 4 -- the host shares (or withdraws) a teacher's classes held with the teacher's business.
  /// [from] is the first day whose classes are shared; without one a new share starts today.
  Future<CommandOutcome<void>> shareHours(String linkId, {required bool share, DateTime? from}) =>
      runCommand(() => _repository.shareHours(linkId, share: share, from: from), what: 'teacher hours not shared');
}

/// #4690 step 4 -- the classes held for [hostWorkspaceId] shared with [workspaceId]; null when the host shares none
/// (the server's refusal of a host that shares nothing). Any other failure is the read's own and goes on.
Future<List<TeacherHours>?> sharedHoursOrNone(
  PartyLinkRepository repository,
  (String workspaceId, String hostWorkspaceId, DateTime from, DateTime to) key,
) async {
  try {
    return await repository.hoursOf(key.$1, key.$2, key.$3, key.$4);
  } catch (error, st) {
    if (appFailureFrom(error) case final Refusal r
        when billingPartyLinkRefusalKindOf(r) == BillingPartyLinkRefusalKind.unknown) {
      TraceLogger.instance.log(TraceLevel.debug, 'money', 'party link hours: the host shares none',
          error: error, stackTrace: st);
      return null;
    }
    Error.throwWithStackTrace(error, st);
  }
}
