// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4105 -- before the number is taken, what an issue still needs and what its
// e-invoice will need. The essentials refuse the issue; the channel's gaps are
// a warning (a paper or PDF invoice is valid without them). The gaps are
// judged on the parties the issue would store, with the very function the
// send sheet uses on the stored ones, so the two moments cannot disagree.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/settled_value.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/e_invoice_routing.dart';
import '../domain/einvoice_channel_check.dart';
import '../domain/einvoice_gateway.dart';
import '../domain/invoice_issue_draft.dart';
import '../providers/money_providers.dart';
import '../providers/money_workspace_seam.dart';
import 'invoice_actions.dart' show workspaceTaxReference;

/// One issue to judge: whose, which month, and what it corrects.
typedef IssueAsk = ({
  String memberId,
  String period,
  InvoiceKind kind,
  String? replacesId,
  String correctionReason,
});

/// The dry run of [ask] in [workspaceId], judged; [iban] is the account the
/// space is paid on (a channel may need it).
Future<IssueJudgement> judgeIssue(
  WidgetRef ref,
  String workspaceId,
  IssueAsk ask, {
  String iban = '',
}) async {
  final draft = await ref
      .read(invoiceIssueDraftsProvider)
      .issueDraft(
        workspaceId: workspaceId,
        memberId: ask.memberId,
        period: ask.period,
        kind: ask.kind,
        replacesId: ask.replacesId,
        correctionReason: ask.correctionReason,
      );
  final seller = draft.seller;
  final buyer = draft.buyer;
  if (seller == null || buyer == null) {
    return (missing: draft.missing, gaps: const <ChannelGap>[]);
  }
  if (_sendingIsOff(ref, draft) || !_mayGoElectronically(ref, workspaceId, ask.memberId, seller)) {
    return (missing: draft.missing, gaps: const <ChannelGap>[]);
  }
  final gateway = await _gateway(ref);
  return (
    missing: draft.missing,
    gaps: channelGapsFor(
      gateway,
      seller: seller,
      buyer: buyer,
      iban: iban,
    ),
  );
}

/// Whether the check of the bill, [draft], says that no platform sends for this business, so that the sending service is not
/// asked. Whoever may set the platform up reads its state in the database instead (`eInvoiceGatewayProvider`). A check that
/// does not say leaves the question open, as does a page left meanwhile.
bool _sendingIsOff(WidgetRef ref, IssueDraft draft) {
  if (draft.sendingInUse != false) return false;
  try {
    return !ref.read(myPermissionsProvider).contains(WorkspacePermission.manageIntegrations);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'who may set up the sending platform was not known', error: e, stackTrace: st);
    return false;
  }
}

/// Whether the bill of [memberId], sold by [seller], may go out electronically ([billMayGoElectronically]), so that the
/// platform is asked for. The business's word on its other customers counts only once this customer's record was read:
/// they may have said otherwise of themselves. A page left meanwhile, like anything not read, leaves the question open.
bool _mayGoElectronically(WidgetRef ref, String workspaceId, String memberId, InvoiceParty seller) {
  try {
    final business = ref.read(currentWorkspaceProvider).settled;
    final customer = ref.read(workspaceMembersProvider).settled?.withJoined.where((m) => m.id == memberId).firstOrNull;
    final described = business != null && business.id == workspaceId && customer != null;
    return billMayGoElectronically(
      sellerCountry: seller.country,
      buyer: described
          ? CustomerCapacity.stated(customer.customerCapacity, legal: InvoiceLegal.fromJson(business.invoiceLegal))
          : CustomerCapacity.unknown,
      reference: workspaceTaxReference(ref),
    );
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'whether a bill goes out electronically was not known', error: e, stackTrace: st);
    return true;
  }
}

/// A failed probe reads as "not configured": nothing is warned about.
Future<EInvoiceGatewayConfig> _gateway(WidgetRef ref) async {
  try {
    return await ref.read(eInvoiceGatewayProvider.future);
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'e-invoice gateway probe failed',
      error: e,
      stackTrace: st,
    );
    return EInvoiceGatewayConfig.notConfigured;
  }
}
