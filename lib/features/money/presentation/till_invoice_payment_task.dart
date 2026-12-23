// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4970 -- the till takes the payment of an invoice already issued: the person picks the invoice (of the sale's customer
// when one is named), the amount paid (at most what is still due) and how it is paid. The server makes a receipt of kind
// payment and settles the invoice by that much; it is no new sale. A payment in cash is confirmed at once, one in another
// tender waits for the business's validation. What the server refuses is said in words, and nothing is taken.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../application/receivables.dart';
import '../application/till_invoice_payment_plan.dart';
import '../domain/till_drawer.dart' show DrawerTill;
import '../domain/till_invoice_payment.dart';
import '../providers/bank_statement_providers.dart' show WorkspaceFeature, enabledFeaturesSyncProvider;
import '../providers/till_drawer_providers.dart';
import '../providers/till_invoice_payment_providers.dart';
import '../providers/till_providers.dart';
import 'invoicing/invoicing_reads.dart';
import 'till_text.dart';

/// The till's action that takes the payment of an invoice; nothing where the business does not invoice or the till has
/// no way to take one.
class TillPayInvoiceAction extends ConsumerWidget {
  const TillPayInvoiceAction({super.key, required this.workspaceId, required this.currency});

  final String workspaceId;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final port = ref.watch(tillInvoicePaymentPortProvider);
    if (port == null || !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoicing)) {
      return const SizedBox.shrink();
    }
    return IconButton(
      key: const ValueKey('till-pay-invoice'),
      tooltip: context.l10n.tillPayInvoiceOpen,
      icon: const Icon(Icons.request_quote_outlined),
      onPressed: () => unawaited(showTillInvoicePayment(
        context,
        workspaceId: workspaceId,
        currency: currency,
        port: port,
        sessionId: tillOpenSessionId(ref, workspaceId),
        customerId: ref.read(tillSessionProvider(workspaceId)).customer.value?.id,
      )),
    );
  }
}

/// The open session of the till being used in [workspaceId]; null where the business runs no till sessions (the server
/// refuses a payment, or its reversal (#5031), without one where it does).
String? tillOpenSessionId(WidgetRef ref, String workspaceId) {
  if (!ref.read(tillSessionsEnabledProvider)) return null;
  final open = [
    for (final t in ref.read(tillDrawerProvider(workspaceId)).value ?? const <DrawerTill>[]) // empty-ok: no till read, no session named
      if (t.isOpen && t.active) t,
  ];
  final chosen = ref.read(tillSessionProvider(workspaceId)).chosenTill.value;
  final till = open.where((t) => t.id == chosen).firstOrNull ?? (open.length == 1 ? open.first : null); // empty-ok: none chosen
  return till?.session?.id;
}

/// What the payment form holds: the invoice, the amount typed, the tender and the request id of this payment.
class _PayForm {
  final amount = TextEditingController();
  Receivable? invoice;
  TillInvoiceTender tender = TillInvoiceTender.cash;

  /// One request id per payment tried: the same one again is a replay, never a second payment.
  late final String requestId = newRequestId();

  void dispose() => amount.dispose();
}

/// Opens the payment of an invoice at the till; says the receipt made once it is taken.
@visibleForTesting
Future<void> showTillInvoicePayment(
  BuildContext context, {
  required String workspaceId,
  required String currency,
  required TillInvoicePaymentPort port,
  required String? sessionId,
  String? customerId,
}) async {
  final form = _PayForm();
  String? said;
  // read before the sheet opens: the sheet never acts through the page's context
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final money = format.moneyIn(currency);
  final done = await showScopedFormSheet(context, (ref) {
    return AppFormSheet(
      title: l10n.tillPayInvoiceOpen,
      submitLabel: l10n.tillPayInvoiceStart,
      submitKey: const ValueKey('till-pay-invoice-start'),
      onDispose: form.dispose,
      validate: () {
        final invoice = form.invoice;
        if (invoice == null) return {'invoice': l10n.tillPayInvoiceChoose};
        return switch (tillInvoiceAmountProblem(format.parseMinor(form.amount.text), invoice.openMinor)) {
          TillInvoiceAmountProblem.notAnAmount => {'amount': l10n.tillPayInvoiceAmountBad},
          TillInvoiceAmountProblem.aboveDue => {'amount': l10n.tillPayInvoiceAboveDue(money.formatMinor(invoice.openMinor))},
          null => const {},
        };
      },
      onSubmit: () async {
        final amount = format.parseMinor(form.amount.text)!;
        try {
          final paid = await sentRequests.send(
            form.requestId,
            () => port.pay(
              workspaceId,
              requestId: form.requestId,
              sessionId: sessionId,
              invoiceId: form.invoice!.invoiceId,
              amountMinor: amount,
              tender: form.tender,
            ),
          );
          said = _paidText(l10n, paid, form.tender, money.formatMinor(paid.dueAfterMinor));
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'money', 'a payment of an invoice at the till refused or failed', error: e, stackTrace: st);
          return knownRefusalText(l10n, e) ?? tillProblemText(l10n, e);
        }
      },
      builder: (context, refresh) {
        final all = ref.watch(invoicingReceivablesProvider);
        if (all == null) return const [LoadingView()];
        final payable = tillPayableInvoices(all, currency: currency, customerId: customerId);
        if (payable.isEmpty) return [Text(l10n.tillPayInvoiceNone, key: const ValueKey('till-pay-invoice-none'))];
        return [
          Text(l10n.tillPayInvoiceIntro),
          const FormGap(),
          AppDropdownField<Receivable>(
            key: const ValueKey('till-pay-invoice-invoice'),
            fieldKey: 'invoice',
            label: l10n.invoicingColInvoice,
            value: form.invoice,
            items: [
              for (final r in payable) (r, l10n.tillPayInvoiceRow(r.number, r.customerName, money.formatMinor(r.openMinor))),
            ],
            itemKey: (r) => ValueKey('till-pay-invoice-${r.invoiceId}'),
            onChanged: (r) {
              form.invoice = r;
              refresh();
            },
          ),
          const FormGap(),
          AppAmountField(
            key: const ValueKey('till-pay-invoice-amount'),
            fieldKey: 'amount',
            controller: form.amount,
            label: l10n.moneyAmountLabel,
            helper: l10n.tillPayInvoiceAmountHelper,
            currency: currency,
            allowNegative: false,
          ),
          const FormGap(),
          AppDropdownField<TillInvoiceTender>(
            key: const ValueKey('till-pay-invoice-tender'),
            label: l10n.tillPayInvoiceTender,
            value: form.tender,
            items: [
              (TillInvoiceTender.cash, l10n.counterSaleTenderCash),
              (TillInvoiceTender.other, l10n.counterSaleTenderOther),
            ],
            onChanged: (t) {
              form.tender = t ?? form.tender;
              refresh();
            },
          ),
        ];
      },
    );
  });
  if (done && context.mounted) {
    if (said case final text?) AppSnack.success(context, text);
  }
}

String _paidText(AppLocalizations l10n, TillInvoicePaid paid, TillInvoiceTender tender, String due) {
  if (tender != TillInvoiceTender.cash) return l10n.tillPayInvoiceWaits(paid.number);
  return paid.dueAfterMinor == 0 ? l10n.tillPayInvoicePaid(paid.number) : l10n.tillPayInvoiceDone(paid.number, due);
}
