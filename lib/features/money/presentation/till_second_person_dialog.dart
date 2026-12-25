// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An act of the till that may need a second person: sent once, and when the business asks for one, sent again under the
// same request id with the approval that person gave with their PIN. Cancelled, the refusal goes on to the sheet, which
// stays open with all that was entered.
import 'package:flutter/widgets.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/till_discount_approval.dart';
import '../domain/till_second_person.dart';
import 'till_pin_dialog.dart';
import 'till_text.dart';

/// What a refused approval says.
String _refusalText(AppLocalizations l10n, TillApprovalRefusal r) => switch (r) {
  TillApprovalRefusal.notAllowed => l10n.tillSecondPersonNotAllowed,
  TillApprovalRefusal.wrongPin => l10n.tillSecondPersonWrongPin,
  TillApprovalRefusal.locked => l10n.tillSecondPersonLocked,
};

/// Who agreed to an act of the till: the second person [approvedBy], or that it was [decidedAlone]; null when the
/// business asked for nobody.
String? tillSecondPersonText(AppLocalizations l10n, {required String? approvedBy, required bool decidedAlone}) {
  if (approvedBy != null) return l10n.tillSecondPersonApprovedBy(approvedBy);
  return decidedAlone ? l10n.tillSecondPersonAlone : null;
}

/// The approval of a second person for [ask], in the money of [currency]; null when it was cancelled.
Future<String?> _askSecondPerson(
  BuildContext context,
  TillSecondPersonPort port,
  String workspaceId,
  TillSecondPersonAsk ask,
  String currency,
) async {
  final l10n = context.l10n;
  final amount = appFormatOf(context).moneyIn(currency).formatMinor(ask.amountMinor);
  final refund = ask.action == TillSecondPersonAction.refund;
  String? approval;
  await showTillPinDialog(
    context,
    TillPinAsk(
      name: 'till-second-person',
      title: refund ? l10n.tillSecondPersonRefundTitle(amount) : l10n.tillSecondPersonDifferenceTitle,
      why: refund ? l10n.tillSecondPersonRefundWhy : l10n.tillSecondPersonDifferenceWhy(amount),
      who: l10n.tillSecondPersonWho,
      nobody: l10n.tillSecondPersonNobody,
      approvers: () => port.secondPersons(workspaceId, ask.action),
      approve: (who, pin) async {
        try {
          switch (await port.approveSecond(workspaceId, ask, approverMemberId: who.memberId, pin: pin)) {
            case TillApproved(:final approvalId):
              approval = approvalId;
              return null;
            case TillApprovalRefused(:final reason):
              return _refusalText(l10n, reason);
          }
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'the second person at the till was refused', error: e, stackTrace: st);
          return tillProblemText(l10n, e);
        }
      },
    ),
  );
  return approval;
}

/// What [send] answers; when the server wants a second person for [ask], they are asked and [send] goes again with their
/// approval. Asked again when what it measures changed meanwhile. The refusal is thrown on when nobody approved, or when
/// this till has no [port] to ask through.
Future<T> sendWithSecondPerson<T>(
  BuildContext context, {
  required TillSecondPersonPort? port,
  required String workspaceId,
  required TillSecondPersonAsk ask,
  required String currency,
  required Future<T> Function(String? approvalId) send,
}) async {
  String? approval;
  while (true) {
    try {
      return await send(approval);
    } on Object catch (e) {
      if (port == null || knownRefusalOf(e) != KnownRefusal.counterSecondPerson || !context.mounted) rethrow;
      approval = await _askSecondPerson(context, port, workspaceId, ask, currency);
      if (approval == null) rethrow;
    }
  }
}
