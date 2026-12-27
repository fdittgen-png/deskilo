// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Before a role of a person ends, the task names the roles that stay and offers to end them too. The roles are kept by
// different features, so the place that ends one asks for the others here, and the app gives them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a person can be in a space.
enum PersonRole { customer, member, teacher, employed, supplier }

/// The person whose role ends: [personId] is null when it could not be read who it is, and the task then says that more
/// roles may stay than it names.
typedef RoleHolder = ({String workspaceId, String? personId, String name});

/// The roles that stay when one role of a person ends, and what the reader chose to end with it.
abstract interface class RolesLeft {
  /// The list for the content of a task that ends the role; its boxes start unticked.
  Widget section();

  /// Asks in a task of its own, for a place without one; [explains] says what the ending does. True when confirmed.
  Future<bool> ask({String? explains});

  /// Ends what was ticked, once the role itself has ended. What does not go through is named and can be tried again.
  Future<void> endTicked();
}

/// Starts [RolesLeft] for the person [holder], whose role [ending] ends; [recordId] is the record of that role where one
/// person can have several, as teacher or supplier.
typedef _RolesLeftOf =
    RolesLeft Function(BuildContext context, {required RoleHolder holder, required PersonRole ending, String? recordId});

/// The roles as the app gives them; null where none does, and a role then ends as it does without the others.
final rolesLeftProvider = Provider<_RolesLeftOf?>((ref) => null, name: 'rolesLeftProvider');
