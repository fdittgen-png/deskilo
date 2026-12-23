// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A2 -- the credit note of an issued standalone invoice: per line, the
// quantity to credit, never above what the live credit notes left of it. A lost
// answer is first looked for by its request id; until it is known the lines are
// locked and a new send is the same attempt, which the server answers with the
// credit note already made: it never credits twice. Every bound checked here is
// checked again by the server.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_credit_note.dart';
import '../../domain/invoice_line_text.dart';
import '../../domain/standalone_invoice.dart';
import '../../providers/money_providers.dart';
import '../../providers/standalone_invoice_providers.dart';
import '../report_strings_l10n.dart';
import '../standalone/line_unit_text.dart';
import '../widgets/command_unknown_dialog.dart';

final _quantityChars = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

/// What is left of [line], with its unit.
String _leftText(AppLocalizations l10n, CreditableLine line) {
  final c = line.line.commercial! as CommercialLineV1;
  final unit = lineUnitName(
    l10n,
    code: c.unit.code,
    label: c.unit.label.isEmpty ? null : c.unit.label,
  );
  return '${line.left.text} $unit';
}

String? _quantityError(
  AppLocalizations l10n,
  CreditableLine line,
  String text,
) => switch (creditQuantityProblem(line, text)) {
  CreditQuantityProblem.malformed ||
  CreditQuantityProblem.notPositive => l10n.invoiceCreditNoteQuantityInvalid,
  CreditQuantityProblem.overLeft => l10n.invoiceCreditNoteAtMost(
    _leftText(l10n, line),
  ),
  null => null,
};

String _refusalText(AppLocalizations l10n, Refusal refusal) =>
    switch (creditNoteRefusalOf(refusal)) {
      CreditNoteRefusal.overLeft => l10n.invoiceCreditNoteRefusedOver,
      CreditNoteRefusal.voided => l10n.invoiceCreditNoteRefusedVoided,
      CreditNoteRefusal.featureOff => l10n.invoiceCreditNoteRefusedOff,
      CreditNoteRefusal.other => l10n.invoiceCreditNoteRefusedOther,
    };

/// The credit note of [invoice], against the [invoices] already read: the
/// sheet's lines, what was typed and the attempt whose answer did not come,
/// sent again as it was, the lines locked until it is known. The line
/// [wholeLineId], when named, starts with everything left of it; the others
/// start empty.
class InvoiceCreditNoteSheet {
  InvoiceCreditNoteSheet(
    this.context,
    this.invoice,
    Iterable<Invoice> invoices, {
    String? wholeLineId,
  }) : l10n = context.l10n,
       providers = ProviderScope.containerOf(context, listen: false),
       lines = creditableLines(invoice, invoices) {
    fields = FormControllers({
      for (final l in lines) l.lineId: l.lineId == wholeLineId ? l.left.text : '',
    });
  }

  final BuildContext context;

  /// Read here, not from the opener's own ref: the opener may be gone while the
  /// sheet is still open.
  final ProviderContainer providers;
  final Invoice invoice;
  final AppLocalizations l10n;
  final List<CreditableLine> lines;
  late final FormControllers fields;
  CreditNoteAttempt? pending;

  CreditNoteIssuance get _issuance => providers.read(creditNoteIssuanceProvider);

  /// Opens the sheet: answers whether a credit note was issued.
  Future<bool> show() => showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.invoiceCreditNoteTitle(invoice.number),
      submitLabel: l10n.invoiceCreditNoteSubmit,
      submitKey: const ValueKey('invoice-credit-submit'),
      onDispose: fields.dispose,
      validate: validate,
      onSubmit: submit,
      builder: build,
    ),
  );

  Map<String, String> validate() => {
    for (final l in lines)
      l.lineId: ?_quantityError(l10n, l, fields[l.lineId].text),
  };

  Future<String?> submit() async {
    final request = creditNoteRequest(lines, {
      for (final l in lines) l.lineId: fields[l.lineId].text,
    });
    if (pending == null && request == null) {
      return l10n.invoiceCreditNoteNothing;
    }
    final attempt = pending ??= CreditNoteAttempt(
      workspaceId: invoice.workspaceId,
      invoiceId: invoice.id,
      requestId: newRequestId(),
      lines: request!,
    );
    final outcome = await _settle(attempt, await _issuance.issue(attempt));
    return outcome == null
        ? l10n.invoiceCreditNoteUnknown
        : _arrive(attempt, outcome);
  }

  /// A lost answer is looked for by its request id: the outcome, or null
  /// while it is still not known.
  Future<CommandOutcome<StandaloneIssued>?> _settle(
    CreditNoteAttempt attempt,
    CommandOutcome<StandaloneIssued> outcome,
  ) async {
    if (outcome is! CommandUnreached<StandaloneIssued>) return outcome;
    if (!context.mounted) return null;
    var current = outcome;
    return showCommandUnknownDialog<CommandOutcome<StandaloneIssued>>(
      context,
      body: l10n.invoiceCreditNoteUnknown,
      check: () async {
        final looked = await _issuance.look(attempt, current);
        if (looked case final CommandUnreached<StandaloneIssued> still) {
          current = still;
          return null;
        }
        return looked;
      },
    );
  }

  /// Where a known answer leads: the credit note named, or the refusal in
  /// words (null closes the sheet).
  String? _arrive(
    CreditNoteAttempt attempt,
    CommandOutcome<StandaloneIssued> outcome,
  ) {
    pending = null;
    switch (outcome) {
      case CommandDone(:final value):
        providers.invalidate(invoicesProvider);
        if (context.mounted) {
          AppSnack.success(
            context,
            value.number == null
                ? l10n.invoiceCreditNoteIssuedFound
                : l10n.invoiceCreditNoteIssued(value.number!),
          );
        }
        return null;
      case CommandRefused(:final refusal):
        TraceLogger.instance.error(
          'money',
          'credit note refused',
          error: refusal,
        );
        return _refusalText(l10n, refusal);
      case CommandHeld() || CommandUnreached():
        pending = attempt;
        return l10n.invoiceCreditNoteUnknown;
    }
  }

  void _creditAll(VoidCallback refresh) {
    for (final l in lines) {
      fields[l.lineId].text = l.left.text;
    }
    refresh();
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final words = reportStringsFor(context);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(l10n.invoiceCreditNoteIntro)),
          HelpDot(
            l10n.invoiceCreditNoteAction,
            anchor: MoneyHelpAnchor.moneyInvoiceCreditNote,
          ),
        ],
      ),
      const FormGap(),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('invoice-credit-all'),
          onPressed: pending != null ? null : () => _creditAll(refresh),
          child: Text(l10n.invoiceCreditNoteAll),
        ),
      ),
      const FormGap(),
      for (final l in lines) ...[
        AppTextField(
          key: ValueKey('invoice-credit-qty-${l.lineId}'),
          controller: fields[l.lineId],
          enabled: pending == null,
          fieldKey: l.lineId,
          label: l10n.invoiceCreditNoteLineLabel(
            invoiceLineText(words, l.line, period: invoice.period),
            _leftText(l10n, l),
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: _quantityChars,
        ),
        const FormGap(),
      ],
    ];
  }
}
