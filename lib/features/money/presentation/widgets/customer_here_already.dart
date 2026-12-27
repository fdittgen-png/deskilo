// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Going on with a customer who is here already, from the form of a new one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../workspace/domain/same_person.dart';
import '../../domain/former_member_facts.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/former_member_providers.dart';
import 'former_member_customer_task.dart';

/// Which of the hits of a form can be taken as the customer, and what follows when one was: a record is named by its id
/// alone, and somebody who left becomes a customer again the way their own page does it.
class CustomerHereAlready {
  CustomerHereAlready(this._ref, {required this.workspaceId, required this.known});

  final WidgetRef _ref;
  final String workspaceId;

  /// The ids of the customers the caller can go on with.
  final Set<String> known;

  PersonHit? _taken;

  /// Closes the form with [hit] through [close]; null when the caller could not go on with it.
  VoidCallback? take(PersonHit hit, VoidCallback close) {
    final keeps = hit.kind == PersonHitKind.formerMember && _ref.read(mayKeepFormerMembersProvider);
    if (!hit.kind.isPersonRecord || !(known.contains(hit.id) || keeps)) return null;
    return () {
      _taken = hit;
      close();
    };
  }

  /// The id of the customer taken, once they are one; null when none was, or when the question to keep somebody who left
  /// was answered with no.
  Future<String?> settled(BuildContext context) async {
    final hit = _taken;
    if (hit == null) return null;
    if (known.contains(hit.id)) return hit.id;
    final facts = await _ref.read(formerMemberFactsProvider((workspaceId: workspaceId, memberId: hit.id)).future);
    if (!context.mounted) return null;
    if (facts.record != FormerMemberRecord.live) {
      await showKeepFormerMember(context, workspaceId: workspaceId, memberId: hit.id, name: hit.name, facts: facts);
      if (!context.mounted) return null;
    }
    _ref.invalidate(billingCustomersProvider(workspaceId));
    final all = await _ref.read(billingCustomersProvider(workspaceId).future);
    return all.any((c) => c.subjectId == hit.id && !c.archived) ? hit.id : null;
  }
}
