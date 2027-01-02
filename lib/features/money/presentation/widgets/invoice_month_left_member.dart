// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the month form says about somebody who left: a month is billed to them as long as they were there in it, and the way
// for anything later is the invoice for goods or services. Said when the form shows a later month for them, and when the
// server refuses a month of somebody who left while it was open.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import '../../providers/billing_customer_names.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_providers.dart' show shownInvoicesReadProvider;
import '../../providers/money_workspace_seam.dart';
import '../was_member_text.dart';
import 'invoice_month_people.dart';

/// Whether [memberId] is somebody of [members] who left.
bool hasLeft(Iterable<Member> members, String? memberId) =>
    members.any((m) => m.id == memberId && m.status == MemberStatus.exited);

/// [memberId] as the month form offers them, when they are somebody of [members] who left; null for anybody else. Their
/// last day is the one their record as a customer keeps, for whoever may read it.
Future<MonthPerson?> leftPersonOf(
  WidgetRef ref,
  String workspaceId,
  Iterable<Member> members,
  String? memberId,
  Map<String, String> names,
) async {
  if (memberId == null || !hasLeft(members, memberId)) return null;
  var known = const <BillingParty>[];
  if (ref.read(billingCustomersReadableProvider)) {
    try {
      known = await ref.read(billingCustomersProvider(workspaceId).future);
    } on Object catch (e, st) {
      // the month still names them; only the sentence for a later month goes without their last day
      TraceLogger.instance.warn('money', 'month form: the customers were not read', error: e, stackTrace: st);
    }
  }
  final record = known.where((p) => p.subjectId == memberId).firstOrNull;
  return (id: memberId, name: names[memberId] ?? record?.displayName ?? '', wasMember: record?.wasMember ?? (until: null));
}

/// The invoices of the business, by which the month form tells what of a month is still to invoice. Without an answer
/// the form offers the whole month, and the server refuses what an invoice already holds.
Future<List<Invoice>> standingInvoices(WidgetRef ref) async {
  try {
    return await ref.read(shownInvoicesReadProvider);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'month form: the invoices were not read', error: e, stackTrace: st);
    return const [];
  }
}

/// The line of the form for a month that began after somebody left; [until] is their last day, null when it is not known.
class InvoiceLeftMemberLine extends StatelessWidget {
  const InvoiceLeftMemberLine({super.key, required this.l10n, required this.until});

  final AppLocalizations l10n;
  final DateTime? until;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: InlineBanner(
      key: const ValueKey('invoice-month-left-member'),
      icon: Icons.person_off_outlined,
      text: until == null ? l10n.invoiceMonthLeftMember : l10n.invoiceMonthLeftMemberUntil(lastMonthText(context, until!)),
      severity: InlineBannerSeverity.info,
    ),
  );
}

/// The words for a [refusal] to bill a month to [memberId] who left meanwhile; null for any other refusal.
///
/// The server answers the same code for a member paused in that month and for a replaced invoice that is gone, so the
/// members are read again: nobody is said to have left who did not.
Future<String?> leftMemberRefusalText(
  WidgetRef ref,
  AppLocalizations l10n,
  Refusal refusal, {
  required String memberId,
}) async {
  if (refusalCodeOf(refusal).code != DkCode.dkn04) return null;
  try {
    final members = await ref.refresh(workspaceMembersProvider.future);
    return hasLeft(members, memberId) ? l10n.invoiceMonthLeftMember : null;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'members not read again after a refused invoice', error: e, stackTrace: st);
    return null;
  }
}
