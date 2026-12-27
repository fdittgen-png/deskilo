// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which roles a person keeps when one ends, and the command that ends each of them: always the one its own page sends.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/app_failure_from.dart';
import '../../core/failure/app_failure.dart';
import '../../core/ids/request_id.dart';
import '../../core/parties/roles_left_seam.dart';
import '../../core/time/clock.dart';
import '../../features/members/application/employment_commands.dart';
import '../../features/members/domain/employment.dart';
import '../../features/members/providers/employment_providers.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/former_member_providers.dart';
import '../../features/money/providers/supplier_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/application/member_admin_commands.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/providers/member_admin_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'person_roles.dart';

/// One role that stays: [id] is its record, [name] what tells two records of one role apart.
typedef RoleKept = ({PersonRole role, String id, String name});

/// The roles [roles] names beside the one that ends, in the order in which they end: the membership last, so that nothing
/// that belongs to it is gone before its own command is sent.
List<RoleKept> rolesKept(PersonRoles roles, String personId, {required PersonRole ending, String? recordId}) {
  final employed = roles.employment?.terms == null ? roles.employment?.employed ?? false : roles.termsAhead.isNotEmpty;
  bool stays(PersonRole role, String id) => role != ending || (recordId != null && id != recordId);
  return [
    if (employed && ending != PersonRole.employed) (role: PersonRole.employed, id: personId, name: ''),
    for (final t in roles.teachers)
      if (!t.retired && stays(PersonRole.teacher, t.id)) (role: PersonRole.teacher, id: t.id, name: t.displayName),
    for (final Supplier s in roles.suppliers)
      if (stays(PersonRole.supplier, s.id)) (role: PersonRole.supplier, id: s.id, name: s.name),
    if (roles.isCustomer && ending != PersonRole.customer) (role: PersonRole.customer, id: personId, name: ''),
    if (roles.isMember && ending != PersonRole.member) (role: PersonRole.member, id: personId, name: ''),
  ];
}

/// Sends the commands that end the roles of the person [who]. Each looks first at what is there now: a role that ended
/// meanwhile, or whose answer got lost, is done, and one that was changed is ended as it stands now.
class RoleEndings {
  RoleEndings(this._scope, this.who);

  final ProviderContainer _scope;
  final PersonKey who;

  /// Keeps the request that ends the membership across the tries.
  final _leaving = EndMembershipAttempt();

  /// Ends [kept] and has everything that shows it read again.
  Future<CommandOutcome<void>> end(RoleKept kept) async {
    final outcome = await switch (kept.role) {
      PersonRole.employed => _employment(),
      PersonRole.teacher => _teacher(kept.id),
      PersonRole.supplier => _command(() => _scope.read(supplierCommandProvider).archive(kept.id)),
      PersonRole.customer => _customer(),
      PersonRole.member => _membership(),
    };
    _readAgain(kept.role);
    return outcome;
  }

  /// One command, its failure told apart from its refusal.
  static Future<CommandOutcome<void>> _command(Future<void> Function() send) => runCommand(send, what: 'role not ended');

  /// The person is employed today and no longer after it.
  Future<CommandOutcome<void>> _employment() => _command(() async {
    final place = (workspaceId: who.workspaceId, memberId: who.personId);
    final now = await _scope.read(employmentRepositoryProvider).of(place.workspaceId, place.memberId);
    if (now.terms?.every((t) => t.standing == EmploymentStanding.past) ?? false) return;
    final commands = _scope.read(employmentCommandsProvider(place));
    final today = _scope.read(businessDateOfProvider)(_scope.read(clockProvider).now());
    try {
      await commands.end(commands.change(follows: now.revision ?? 0, requestId: newRequestId()), lastDay: today);
    } on Object catch (e, st) {
      // terms that last until today at the most have their end already
      if (EmploymentRefusal.of(e) != EmploymentRefusal.nothingToEnd) Error.throwWithStackTrace(e, st);
    }
  });

  /// Retires the teacher; the classes they gave keep them.
  Future<CommandOutcome<void>> _teacher(String id) => _command(
    () => _scope
        .read(sessionResourceRepositoryProvider)
        .setPractitionerRetired(who.workspaceId, id, retiredAt: _scope.read(clockProvider).now()),
  );

  /// Archives the billing record at the revision it has now.
  Future<CommandOutcome<void>> _customer() async {
    final read = await runCommand(
      () => _scope.refresh(billingCustomersProvider(who.workspaceId).future),
      what: 'customers not read before a role ends',
    );
    return switch (read) {
      CommandDone(:final value) => switch (value.where((c) => c.subjectId == who.personId).firstOrNull) {
        final party? when !party.archived =>
          await _scope.read(billingCustomerCommandProvider).archive(who.workspaceId, party, archived: true),
        _ => const CommandDone<void>(null),
      },
      CommandRefused(:final refusal, :final stack) => CommandRefused<void>(refusal, stack: stack),
      CommandHeld(:final eventId) => CommandHeld<void>(eventId),
      CommandUnreached(:final failure, :final stack) => CommandUnreached<void>(failure, stack: stack),
    };
  }

  /// Ends the membership, unless it has ended.
  Future<CommandOutcome<void>> _membership() async {
    final outcome = await _command(() async {
      final all = await _scope.refresh(workspaceMembersProvider.future);
      if (all.any((m) => m.id == who.personId && m.status == MemberStatus.exited)) return;
      await _scope.read(memberAdminCommandsProvider).endMembership(who.personId, _leaving);
    });
    _leaving.settled(outcome);
    return outcome;
  }

  /// Has the pages that show [role] read it again.
  void _readAgain(PersonRole role) {
    final id = who.workspaceId;
    switch (role) {
      case PersonRole.employed:
        _scope
          ..invalidate(employmentOfProvider)
          ..invalidate(employeesProvider);
      case PersonRole.teacher:
        _scope.invalidate(sessionPractitionersProvider(id));
      case PersonRole.supplier:
        _scope.invalidate(suppliersProvider(id));
      case PersonRole.customer:
        _scope
          ..invalidate(billingCustomersProvider(id))
          ..invalidate(formerMemberFactsProvider);
      case PersonRole.member:
        // whoever leaves keeps their teacher record, no longer linked to a member
        _scope
          ..invalidate(workspaceMembersProvider)
          ..invalidate(sessionPractitionersProvider(id))
          ..invalidate(billingCustomersProvider(id))
          ..invalidate(formerMemberFactsProvider);
    }
  }
}
