// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer group: how a business sorts its billing customers (a code and a name
// of its own). A group is archived, never deleted: it stays on the customers
// that have it and is given to no other. Pure Dart: the limits and the rules a
// form checks before it sends are here; the server decides again.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The longest code and name a group takes, as the server's table checks them.
abstract final class CustomerGroupLimits {
  static const code = 20;
  static const name = 80;
}

/// The names of the fields a group is written with, as the server names them in a refusal and a form names them.
abstract final class CustomerGroupFields {
  static const code = 'code';
  static const name = 'name';
}

/// One group of a business, as the groups' list and a customer's row name it.
class CustomerGroup {
  const CustomerGroup({
    required this.id,
    required this.code,
    required this.name,
    this.archived = false,
    this.revision = 1,
  });

  /// Tolerant of a field a later server adds.
  factory CustomerGroup.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'customer group');
    return CustomerGroup(
      id: r.string('id'),
      code: r.stringOr('code'),
      name: r.stringOr('name'),
      archived: r.isTrue('archived'),
      revision: r.integer('revision'),
    );
  }

  final String id;

  /// The business's own short code, unique among its groups whatever the case.
  final String code;
  final String name;

  /// Archived: given to no other customer, kept on the customers that have it.
  final bool archived;

  /// The revision the editor read: a change is refused when it has moved.
  final int revision;
}

/// The groups an editor of a customer offers, and the failure when they could not be read: then none are known, which is
/// not the same as a business without groups.
typedef OfferedCustomerGroups = ({List<CustomerGroup> groups, Object? failure});

/// Why a change of a group, or of a customer's group, was not made.
enum CustomerGroupProblem {
  /// The code is missing or too long.
  codeInvalid,

  /// The name is missing or too long.
  nameInvalid,

  /// Another group of the business has the code, whatever its case.
  codeTaken,

  /// The group is not (or no longer) one of the business's.
  unknown,

  /// The group is archived: no other customer is put in it.
  archived,

  /// Someone changed the group since it was read.
  stale,

  /// The person may not manage the billing customers.
  notAllowed,

  /// Anything else: no connection, a customer that is not the business's.
  failed,
}

/// The rules [code] and [name] pass before they are sent, by the field each problem shows under; empty when both do.
Map<String, CustomerGroupProblem> validateCustomerGroup({required String code, required String name}) => {
  if (code.trim().isEmpty || code.trim().length > CustomerGroupLimits.code) CustomerGroupFields.code: CustomerGroupProblem.codeInvalid,
  if (name.trim().isEmpty || name.trim().length > CustomerGroupLimits.name) CustomerGroupFields.name: CustomerGroupProblem.nameInvalid,
};

/// The groups of a business's billing customers, and which group a customer is in.
abstract class CustomerGroupRepository {
  /// Every group of [workspaceId], archived ones included and last.
  Future<List<CustomerGroup>> groups(String workspaceId);

  /// Makes a group ([existing] null), or edits [existing] at the revision it was read. Once per [requestId].
  Future<CustomerGroup> save(
    String workspaceId, {
    CustomerGroup? existing,
    required String code,
    required String name,
    required String requestId,
  });

  /// Archives [group] ([archived] true) or takes it back, at the revision it was read. Once per [requestId].
  Future<void> setArchived(
    String workspaceId,
    CustomerGroup group, {
    required bool archived,
    required String requestId,
  });

  /// Puts the billing customer [subjectId] in the group [groupId], or in none (null).
  Future<void> give(String workspaceId, String subjectId, String? groupId);
}
