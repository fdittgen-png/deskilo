// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Payment received: a payment recorded on its invoice in one step. How much, on which day and which way; a part leaves
// the rest due, more stays the customer's credit. What is sent is what stood in the form when Save was pressed. While
// the answer is not known the entries rest and Save sends the same request, which the server books once.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receive_invoice_payment.dart';
import '../../domain/invoice_balance.dart';
import '../../domain/invoice_payment.dart';
import '../../domain/invoice_payment_entry.dart';
import '../../domain/payment_method.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/invoice_payment_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/outstanding_attempts.dart';
import '../../providers/pay_back_providers.dart';
import '../payment_method_labels.dart';
import 'credit_note_held.dart';
import 'invoicing_reads.dart' show paymentFormWaysProvider;

/// What is still due on [invoice]; null while the documents or their payments are not read.
int? _dueOf(WidgetRef ref, Invoice invoice) {
  final invoices = ref.read(invoicesProvider), matches = ref.read(invoiceMatchesProvider);
  if (!invoices.hasValue || !matches.hasValue) return null;
  final byInvoice = matches.requireValue;
  return invoiceBalanceOf(
    invoice,
    byInvoice[invoice.id],
    all: invoices.requireValue,
    matches: byInvoice,
  ).stillDueCents;
}

/// The sentence for a payment the server refused.
String _refusalText(AppLocalizations l10n, Refusal refusal) => switch (refusal.code) {
  DkCode.dkc17 => l10n.claimRefusedInput,
  DkCode.dkc07 => l10n.creditRefusedAmount,
  DkCode.dkc06 => l10n.claimRefusedAlreadyInPayment,
  DkCode.dkc11 => l10n.claimRefusedCurrency,
  DkCode.dkb08 => l10n.creditRefusedClosed,
  // The same code names a bank movement elsewhere; here it is an invoice that is not there any more.
  DkCode.dkb02 => l10n.invoicePageUnreadable,
  _ => knownRefusalText(l10n, refusal) ?? causeUnknown(l10n, l10n.invoicePaymentRefused),
};

/// The form for a payment of [invoice]: what was entered, and the request whose answer did not come.
class InvoicePaymentForm {
  InvoicePaymentForm._(BuildContext context, WidgetRef ref, this.invoice, {required int due, InvoicePaymentRequest? sent})
    : l10n = context.l10n,
      _format = appFormatOf(context),
      navigator = Navigator.of(context, rootNavigator: true),
      _outstanding = ref.read(outstandingInvoicePaymentsProvider),
      _knownDue = due,
      _request = sent,
      _unknown = sent != null,
      _noteOpen = sent != null && sent.note.isNotEmpty,
      _way =
          sent?.method ??
          proposedPaymentMethod(invoiceMethod: invoice.paymentMethod, used: ref.read(paymentFormWaysProvider)),
      _today = ref.read(invoicingBusinessProvider).dayOf(ref.read(clockProvider).now()) {
    _day = (date: sent?.paidOn ?? _today, problem: null);
    _fields = FormControllers({
      _amountField: amountInputText(
        sent?.amountCents ?? due,
        currency: invoice.currency,
        locale: _format.locale,
      ),
      _noteField: sent?.note ?? '',
    });
  }

  /// Records a payment of [invoice]: the one form every entrance leads to. True when it was booked, false when it was
  /// left or waits for a second person.
  static Future<bool> open(BuildContext context, WidgetRef ref, Invoice invoice) async {
    final sent = ref.read(outstandingInvoicePaymentsProvider)[invoice.id];
    final due = _dueOf(ref, invoice);
    // Settled meanwhile, or not known: nothing to propose. A payment without an answer is still gone on with.
    if (sent == null && (due == null || due <= 0)) {
      AppSnack.info(context, context.l10n.refusalChangedMeanwhile, replace: true);
      return false;
    }
    final sheet = InvoicePaymentForm._(context, ref, invoice, due: due ?? 0, sent: sent);
    // The page under the form may be built again (the window changes size), so the form hangs on the navigator.
    await showScopedFormSheet(sheet.navigator.context, sheet.form);
    return sheet.booked;
  }

  static const _amountField = 'amount', _dayField = 'day', _noteField = 'note';

  final Invoice invoice;
  final AppLocalizations l10n;
  final AppFormat _format;

  /// What the form is opened on: nothing after the opening goes through the page that asked for it.
  final NavigatorState navigator;

  /// The scope of the open form, for its reads and its messages.
  late WidgetRef _form;

  /// The payments whose answer is outstanding, this one among them from the moment it is sent until it is answered.
  final OutstandingAttempts<InvoicePaymentRequest> _outstanding;

  /// Today, in the business's time zone.
  final DateTime _today;

  late final FormControllers _fields;
  late DateRead _day;
  PaymentMethod _way;

  /// What is still due, as last read.
  int _knownDue;

  /// What was sent: Save sends it again under its own request id while its answer is not known.
  InvoicePaymentRequest? _request;

  /// Whether the answer to [_request] is not known, whether the server is being asked, whether the note is unfolded.
  bool _unknown, _asking = false, _noteOpen;

  /// Whether the payment was booked.
  bool booked = false;

  /// What is still due now, or as last read while it is read again.
  int get _due => _knownDue = _dueOf(_form, invoice) ?? _knownDue;

  /// The amount as typed, read.
  AmountRead get _amount =>
      _format.readAmount(_fields[_amountField].text, currency: invoice.currency, allowNegative: false);

  /// The form itself, in the scope it is opened with.
  AppFormSheet form(WidgetRef ref) {
    _form = ref;
    return AppFormSheet(
      title: l10n.invoicePaymentTitle(invoice.number),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('invoice-payment-save'),
      onDispose: _fields.dispose,
      validate: _validate,
      onSubmit: _submit,
      pinned: (_) => _outcome(),
      builder: _build,
    );
  }

  /// What is wrong with the entries, by field.
  FieldErrors _validate() {
    if (_unknown) return const {}; // sent as they stand
    final (:minor, :problem) = _amount;
    final problems = invoicePaymentProblems(amountCents: minor, paidOn: _day.date, today: _today);
    return {
      if (problem != null)
        _amountField: amountInputProblemText(l10n, problem, currency: invoice.currency)
      else if (problems.contains(InvoicePaymentProblem.amount))
        _amountField: l10n.creditRefusedAmount,
      if (problems.contains(InvoicePaymentProblem.day)) _dayField: l10n.invoicePaymentDayRange,
    };
  }

  /// The request made of the entries as they stand. The same entries keep their request, others are a new one: only a
  /// refusal, which booked nothing, lets them be changed.
  InvoicePaymentRequest _taken() {
    final sent = _request;
    if (_unknown && sent != null) return sent;
    final note = _fields[_noteField].text.trim();
    final cents = _amount.minor!, day = _day.date!;
    final same =
        sent != null && sent.amountCents == cents && sent.paidOn == day && sent.method == _way && sent.note == note;
    return same
        ? sent
        : InvoicePaymentRequest(
            requestId: newRequestId(),
            workspaceId: invoice.workspaceId,
            invoiceId: invoice.id,
            amountCents: cents,
            method: _way,
            paidOn: day,
            note: note,
          );
  }

  /// Sends the payment. Null closes the form; a sentence is shown in it and it stays open with what was typed.
  Future<String?> _submit() async {
    if (_asking) return null;
    if (!_outstanding.isSignedIn(_form)) return l10n.payBackAccountUnconfirmed;
    final request = _request = _taken();
    _asking = true;
    _outstanding[invoice.id] = request;
    try {
      return _arrive(await sendInvoicePayment(_form.read(invoiceCommandsProvider), request));
    } finally {
      _asking = false;
    }
  }

  /// Where an answer leads: said in words and the form closed, or the reason shown in the open form.
  String? _arrive(CommandOutcome<InvoicePaymentTaken> outcome) {
    final context = _form.context;
    _unknown = outcome is CommandUnreached<InvoicePaymentTaken>;
    if (!_unknown) _outstanding.remove(invoice.id);
    // Also after a refusal: what is due may have changed, which is why it was refused.
    if (context.mounted) _readAgain();
    switch (outcome) {
      case CommandDone(:final value):
        // a state this app does not know is not said to be paid either
        final waits = value.state != InvoicePaymentState.booked;
        booked = !waits;
        if (!context.mounted) return null;
        waits ? AppSnack.info(context, l10n.invoicePaymentWaits) : AppSnack.success(context, _bookedText(value));
        return null;
      case CommandHeld():
        if (context.mounted) AppSnack.info(context, l10n.invoicePaymentWaits);
        return null;
      case CommandRefused(:final refusal):
        return _refusalText(l10n, refusal);
      case CommandUnreached():
        return l10n.invoicePaymentUnknown;
    }
  }

  /// Reads again what a payment changes: the invoice, its payments, the customer's account and the orders.
  void _readAgain() {
    readAfterPayBack(_form);
    _form
      ..invalidate(businessOrdersProvider(invoice.workspaceId))
      ..invalidate(customerOrdersProvider(invoice.workspaceId))
      // the page of the order may be open under the invoice's, and which order that is the invoice does not say
      ..invalidate(customerOrderProvider);
  }

  /// What a booked payment made of the invoice, in the server's own figures.
  String _bookedText(InvoicePaymentTaken taken) {
    final leadsTo = switch (taken) {
      InvoicePaymentTaken(:final dueAfterCents) when dueAfterCents > 0 => (
        result: InvoicePaymentResult.rest,
        cents: dueAfterCents,
      ),
      InvoicePaymentTaken(:final excessCents) when excessCents > 0 => (
        result: InvoicePaymentResult.credit,
        cents: excessCents,
      ),
      _ => (result: InvoicePaymentResult.paid, cents: 0),
    };
    return '${l10n.invoicePaymentRecorded} · ${_words(leadsTo, saved: true)}';
  }

  /// [leadsTo] in words; an invoice is called paid only once the payment is [saved].
  String _words(({InvoicePaymentResult result, int cents}) leadsTo, {bool saved = false}) {
    final amount = _format.moneyIn(invoice.currency).formatMinor(leadsTo.cents);
    return switch (leadsTo.result) {
      InvoicePaymentResult.paid => saved ? l10n.invoicePaymentPaysAll : l10n.invoicePaymentWillPayAll,
      InvoicePaymentResult.rest => l10n.invoicePaymentLeaves(amount),
      InvoicePaymentResult.credit => l10n.invoicePaymentCredit(amount),
    };
  }

  /// The line above the buttons: what Save will do, also heard when it changes. It follows what is due while that is
  /// read again, and is empty while the answer to a sent payment is missing.
  Widget _outcome() => Consumer(
    builder: (context, ref, _) {
      ref
        ..watch(invoicesProvider)
        ..watch(invoiceMatchesProvider);
      final leadsTo = _unknown ? null : invoicePaymentLeadsTo(_amount.minor, dueCents: _due);
      return leadsTo == null
          ? const SizedBox.shrink()
          : Semantics(
              liveRegion: true,
              child: Text(_words(leadsTo), key: const ValueKey('invoice-payment-outcome')),
            );
    },
  );

  /// The form: at rest while the server is asked, and as it was sent while the answer is not known.
  List<Widget> _build(BuildContext context, VoidCallback refresh) => [
    CreditNoteHeld(
      held: _asking,
      staysOpen: true,
      child: CreditNoteHeld(
        held: _unknown,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _entries(context, refresh)),
      ),
    ),
  ];

  /// Amount, day, way, and the note once it is asked for.
  List<Widget> _entries(BuildContext context, VoidCallback refresh) => [
    if (_unknown) ...[Text(l10n.invoicePaymentUnknown), const FormGap()],
    AppAmountField(
      key: const ValueKey('invoice-payment-amount'),
      controller: _fields[_amountField],
      fieldKey: _amountField,
      label: l10n.invoicePaymentAmount,
      currency: invoice.currency,
      allowNegative: false,
      onChanged: (_) => refresh(),
    ),
    const FormGap(),
    AppDateField(
      key: const ValueKey('invoice-payment-day'),
      label: l10n.invoicePaymentDay,
      fieldKey: _dayField,
      value: _day.date,
      last: _today,
      pickerHelpText: l10n.invoicePaymentDay,
      onChanged: (read) => _day = read,
    ),
    const FormGap(),
    Text(l10n.invoicePaymentWay, style: Theme.of(context).textTheme.titleSmall),
    const FormGap.small(),
    AppChoiceChips<PaymentMethod>(
      key: const ValueKey('invoice-payment-way'),
      selected: _way,
      // recorder-key-exempt: each choice below carries its key
      onSelected: (way) {
        _way = way;
        refresh();
      },
      choices: [
        for (final way in PaymentMethod.displayOrder)
          AppChoice(
            value: way,
            label: paymentMethodLabel(l10n, way),
            key: ValueKey('invoice-payment-way-${way.wireName}'),
          ),
      ],
    ),
    const FormGap(),
    if (_noteOpen)
      AppTextField(
        key: const ValueKey('invoice-payment-note'),
        controller: _fields[_noteField],
        label: l10n.invoicePaymentNote,
        maxLines: 2,
      )
    else
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('invoice-payment-note-add'),
          onPressed: () {
            _noteOpen = true;
            refresh();
          },
          child: Text(l10n.tillNoteAdd),
        ),
      ),
  ];
}
