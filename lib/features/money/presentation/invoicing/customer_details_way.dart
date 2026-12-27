// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the missing details of a customer are entered. The page of somebody who left has no form for them unless they are
// a customer of the business: they are kept as one first, by whoever may do that.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_names.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/former_member_providers.dart';
import '../../providers/invoicing_overview_providers.dart' show ReadOnce;
import '../../providers/money_workspace_seam.dart';
import '../widgets/former_member_customer_task.dart';

/// The way to the details of a customer.
enum CustomerDetailsWay {
  /// Their page, which has the form.
  page,

  /// They left and are no customer yet: they are kept as one.
  keep,

  /// They left, are no customer, and the person signed in may not make them one: there is nothing to open.
  none,
}

/// The way to the details of [memberId] in the business [workspaceId]; [get] is the watch of a widget that shows it, or
/// the read of a tap. While the members or the customers are not read it is their page, as for a member.
CustomerDetailsWay customerDetailsWay(ReadOnce get, String workspaceId, String memberId) {
  final members = get(workspaceMembersProvider).settled ?? const <Member>[]; // empty-ok: their page until read
  // the business keeps the profile of a managed member itself, on their page, also after they left
  final left = members.any((m) => m.id == memberId && m.status == MemberStatus.exited && !m.isManaged);
  if (!left) return CustomerDetailsWay.page;
  if (get(billingCustomersReadableProvider)) {
    final customers = get(billingCustomersProvider(workspaceId)).settled;
    if (customers == null || customers.any((p) => p.subjectId == memberId && !p.archived)) return CustomerDetailsWay.page;
  }
  return get(mayKeepFormerMembersProvider) ? CustomerDetailsWay.keep : CustomerDetailsWay.none;
}

/// What the button that opens [way] says; [page] are its words for somebody's page.
String customerDetailsWayText(BuildContext context, CustomerDetailsWay way, {required String page}) =>
    way == CustomerDetailsWay.keep ? context.l10n.formerMemberKeep : page;

/// Opens the way to the details of a customer.
class CustomerDetailsOpener {
  const CustomerDetailsOpener(this._ref);

  final WidgetRef _ref;

  /// Opens [way] to the details of [memberId], called [name]. Somebody who turns out to be a customer already, or who
  /// cannot be kept as one, has their page opened.
  Future<void> open(
    BuildContext context, {
    required CustomerDetailsWay way,
    required String workspaceId,
    required String memberId,
    required String name,
  }) async {
    if (way == CustomerDetailsWay.none) return;
    if (way == CustomerDetailsWay.keep) {
      final facts = await _ref.read(formerMemberFactsProvider((workspaceId: workspaceId, memberId: memberId)).future);
      if (!context.mounted) return;
      if (facts.possible && (facts.record == FormerMemberRecord.none || facts.record == FormerMemberRecord.archived)) {
        await showKeepFormerMember(context, workspaceId: workspaceId, memberId: memberId, name: name, facts: facts);
        if (context.mounted) readFormerMembersAgain(_ref, workspaceId);
        return;
      }
    }
    await context.push<void>(Routes.member(memberId));
  }
}
