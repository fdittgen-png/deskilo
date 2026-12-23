// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Paying a credit note back, whole or in parts: how much, on which day and
// which way, or kept as credit for the customer's next invoice. What is sent is
// what stood in the form when its button was pressed. A lost answer is looked
// for by its request id; until it is known the entries rest and a new send is
// the same request, which the server records once. Every bound checked here is
// checked again by the server.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/invoice_action.dart';
import '../../domain/invoice_balance.dart';
import '../../providers/money_providers.dart';
import '../../providers/outstanding_attempts.dart';
import '../../providers/pay_back_providers.dart';
import '../../providers/recorded_invoices.dart';
import '../widgets/command_unknown_dialog.dart';
import 'credit_note_held.dart';
import 'credit_note_words.dart';

/// Pays credit note [note] back: the one form every entrance leads to. Nothing
/// opens while another payout waits, nor while it is not known whether one does;
/// the reason is said instead. True when something was paid back or kept as
/// credit, false also when it waits for a second person.
Future<bool> payBackCreditNote(
  BuildContext context,
  WidgetRef ref,
  Invoice note,
) async {
  final l10n = context.l10n;
  final sent = ref.read(outstandingPayBacksProvider)[note.id];
  final due = _dueOf(ref, note);
  final wait = ref.read(payBackReadProvider).waitOf(note.id);
  if (sent == null) {
    if (wait == PayBackWait.waiting) {
      AppSnack.info(context, l10n.payBackWaits, replace: true);
      return false;
    }
    if (due == null || wait == PayBackWait.unread) {
      AppSnack.error(context, l10n.payBackUnread);
      return false;
    }
    if (due == 0) {
      AppSnack.info(context, l10n.refusalNothingToRefund, replace: true);
      return false;
    }
  }
  final sheet = _PayBackSheet(context, ref, note, due: due ?? 0, sent: sent);
  // The page under the form may be built again (the window changes size), so
  // the form hangs on the navigator, not on that page.
  await showScopedFormSheet(sheet.navigator.context, sheet.form);
  return sheet.applied;
}

/// What is to be paid back on [note]; null while the documents or what stands
/// against them are not read.
int? _dueOf(WidgetRef ref, Invoice note) {
  final invoices = ref.read(shownInvoicesProvider);
  final matches = ref.read(invoiceMatchesProvider);
  return invoices.hasValue && matches.hasValue
      ? creditNoteRefundDueCents(
          note,
          all: invoices.requireValue,
          matches: matches.requireValue,
        )
      : null;
}

/// The form's frame, whose button is worded by the way that is chosen.
class _PayBackForm extends AppFormSheet {
  const _PayBackForm({
    required super.title,
    required super.builder,
    required super.onSubmit,
    required super.submitKey,
    required super.validate,
    required super.onDispose,
    required this.label,
  }) : super(submitLabel: '');

  /// The words of the button now.
  final String Function() label;

  @override
  String get submitLabel => label();
}

/// The form for paying [note] back: what was entered, and the attempt whose
/// answer did not come, sent again as it was.
class _PayBackSheet {
  _PayBackSheet(
    BuildContext context,
    WidgetRef ref,
    this.note, {
    required int due,
    InvoiceActionAttempt? sent,
  }) : l10n = context.l10n,
       _format = appFormatOf(context),
       navigator = Navigator.of(context, rootNavigator: true),
       _outstanding = ref.read(outstandingPayBacksProvider),
       _knownDue = due,
       _attempt = sent,
       _unknown = sent != null,
       _way = sent?.way ?? RefundWay.transfer,
       _today = ref
           .read(invoicingBusinessProvider)
           .dayOf(ref.read(clockProvider).now()),
       _noteDay = ref.read(invoicingBusinessProvider).dayOf(note.issuedAt) {
    _day = (date: sent?.day ?? _today, problem: null);
    _fields = FormControllers({
      amountField: amountInputText(
        sent?.amountCents ?? due,
        currency: note.currency,
        locale: _format.locale,
      ),
      _noteField: sent?.note ?? '',
    });
  }

  static const amountField = 'amount', dayField = 'day', _noteField = 'note';

  final Invoice note;
  final AppLocalizations l10n;
  final AppFormat _format;

  /// What the form is opened on: nothing after the opening goes through the page
  /// that asked for it.
  final NavigatorState navigator;

  /// The scope of the open form, for its reads and its messages.
  late WidgetRef _form;

  /// The payouts whose answer is outstanding, this one among them from the
  /// moment it is sent until its outcome is known. They belong to the account
  /// that opened the form.
  final OutstandingAttempts<InvoiceActionAttempt> _outstanding;

  /// The days a payout may have: from the credit note's to today, both of the
  /// business.
  final DateTime _today, _noteDay;

  late final FormControllers _fields;
  late DateRead _day;
  RefundWay _way;

  /// The refund due as last read.
  int _knownDue;

  /// What was sent: a retry sends it again under its own request id. Other
  /// entries make a new one.
  InvoiceActionAttempt? _attempt;

  /// Whether the answer to [_attempt] is not known.
  bool _unknown;

  /// Whether the server is being asked: the entries rest until it answered.
  bool _asking = false;

  /// The refund due now, or as last read while it is read again.
  int get _due => _knownDue = _dueOf(_form, note) ?? _knownDue;

  /// Whether the amount is kept as credit.
  bool get _keeps => _way == RefundWay.credit;

  /// The amount as typed, read.
  AmountRead get _amount => _format.readAmount(
    _fields[amountField].text,
    currency: note.currency,
    allowNegative: false,
  );

  /// [cents] in the currency of the credit note.
  String _amountText(int cents) => _format.moneyIn(note.currency).formatMinor(cents);

  /// Whether something was paid back or kept as credit.
  bool applied = false;

  /// The form itself, in the scope it is opened with.
  AppFormSheet form(WidgetRef ref) {
    _form = ref;
    return _PayBackForm(
      title: l10n.payBackTitle(note.number),
      label: () => _keeps ? l10n.payBackKeepAction : l10n.payBackAction,
      submitKey: const ValueKey('pay-back-submit'),
      onDispose: _fields.dispose,
      validate: validate,
      onSubmit: () async {
        final result = await _submit();
        applied = result.applied;
        return result.problem;
      },
      builder: _build,
    );
  }

  /// What is wrong with the entries, by field.
  FieldErrors validate() {
    if (_unknown) return const {}; // sent as they stand
    final (:minor, :problem) = _amount;
    final due = _due;
    final amount = problem != null
        ? amountInputProblemText(l10n, problem, currency: note.currency)
        : minor == null || minor <= 0
        ? l10n.creditRefusedAmount
        : minor > due
        ? l10n.payBackAtMost(_amountText(due))
        : null;
    return {
      amountField: ?amount,
      if (!_dayTaken) dayField: l10n.payBackDayRange(_dayText(_noteDay)),
    };
  }

  /// Whether the day that was entered may be the day of a payout.
  bool get _dayTaken => switch (_day.date) {
    final day? => !day.isAfter(_today) && !day.isBefore(_noteDay),
    null => false,
  };

  /// [day] as the app writes dates.
  String _dayText(DateTime day) => _format.dates(DateShape.date).format(day);

  /// Sends what stands in the form, or what was sent before while its answer is
  /// not known: the sentence to show when it is not settled, and whether
  /// something was paid back or kept.
  Future<({String? problem, bool applied})> _submit() async {
    const rests = (problem: null, applied: false);
    if (_asking) return rests;
    if (!_outstanding.isSignedIn(_form)) {
      return (problem: l10n.payBackAccountUnconfirmed, applied: false);
    }
    final attempt = _attempt = _taken();
    _asking = true;
    _outstanding[note.id] = attempt;
    try {
      final actions = _form.read(invoiceReceiptActionsProvider);
      return await _arrive(
        attempt,
        await _settle(actions, attempt, await actions.run(attempt)),
      );
    } finally {
      _asking = false;
    }
  }

  /// The attempt made of the entries as they stand now. The same entries keep
  /// their request, others are a new one.
  InvoiceActionAttempt _taken() {
    final sent = _attempt;
    if (_unknown && sent != null) return sent;
    final text = _fields[_noteField].text.trim();
    final cents = _amount.minor!, day = _day.date!;
    final same =
        sent != null &&
        sent.amountCents == cents &&
        sent.day == day &&
        sent.way == _way &&
        sent.note == text;
    return same
        ? sent
        : InvoiceActionAttempt(
            workspaceId: note.workspaceId,
            invoiceId: note.id,
            kind: InvoiceActionKind.refundCreditNote,
            requestId: newRequestId(),
            note: text,
            amountCents: cents,
            day: day,
            way: _way,
          );
  }

  /// A lost answer is looked for by its request id: the outcome, or null while
  /// it is still not known.
  Future<CommandOutcome<void>?> _settle(
    InvoiceReceiptActions actions,
    InvoiceActionAttempt attempt,
    CommandOutcome<void> outcome,
  ) async {
    if (outcome is! CommandUnreached<void>) return outcome;
    final context = _form.context;
    if (!context.mounted) return null;
    var current = outcome;
    return showCommandUnknownDialog<CommandOutcome<void>>(
      context,
      body: l10n.payBackUnknown,
      check: () async {
        final looked = await actions.look(attempt, current);
        if (looked is! CommandUnreached<void>) return looked;
        current = looked;
        return null;
      },
    );
  }

  /// Where an answer leads: what came of it in words and the form closed, or
  /// the refusal said in the open form.
  Future<({String? problem, bool applied})> _arrive(
    InvoiceActionAttempt attempt,
    CommandOutcome<void>? outcome,
  ) async {
    final context = _form.context;
    if (outcome == null || outcome is CommandUnreached<void>) {
      _unknown = true;
      if (context.mounted) readAfterPayBack(_form);
      return (problem: l10n.payBackUnknown, applied: false);
    }
    _outstanding.remove(note.id);
    _unknown = false;
    if (context.mounted) readAfterPayBack(_form);
    switch (outcome) {
      case CommandDone():
        // Applied, yet the part may wait where payments need a second person.
        final waits = context.mounted ? await _partWaits() : null;
        if (context.mounted) {
          final amount = _amountText(attempt.amountCents!);
          switch (waits) {
            case true:
              AppSnack.info(context, l10n.payBackWaits);
            case null:
              AppSnack.info(context, l10n.payBackRecorded(amount));
            case false:
              AppSnack.success(
                context,
                attempt.way == RefundWay.credit
                    ? l10n.payBackKept(amount)
                    : l10n.payBackDone(amount),
              );
          }
        }
        return (problem: null, applied: waits == false);
      case CommandHeld():
        if (context.mounted) AppSnack.info(context, l10n.payBackWaits);
        return (problem: null, applied: false);
      case CommandRefused(:final refusal):
        TraceLogger.instance.error(
          'money',
          'credit note payout refused',
          error: refusal,
        );
        if (refusal.cause is InvoiceActionDeclined) {
          _attempt = null; // decided: asking again is a new request
          return (problem: l10n.invoiceActionDeclined, applied: false);
        }
        return (problem: creditNoteRefusalText(l10n, refusal), applied: false);
      case CommandUnreached():
        return (problem: l10n.payBackUnknown, applied: false);
    }
  }

  /// Whether a part of [note] waits for a second person, read from the server;
  /// null when that could not be read.
  Future<bool?> _partWaits() async {
    try {
      final parts = await _form
          .read(invoiceQueriesProvider)
          .fetchCreditNoteRefunds(note.workspaceId);
      return (parts[note.id] ?? const []).any((part) => part.pending);
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'credit note parts unreadable',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  /// The form: at rest while the server is asked, and as it was sent while the
  /// answer is not known.
  List<Widget> _build(BuildContext context, VoidCallback refresh) => [
    CreditNoteHeld(
      held: _asking,
      staysOpen: true,
      child: CreditNoteHeld(
        held: _unknown,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _entries(refresh),
        ),
      ),
    ),
  ];

  /// The entries, under what the business owes and above what is left of it.
  List<Widget> _entries(VoidCallback refresh) => [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _live(
            (due) => _unknown ? l10n.payBackUnknown : l10n.payBackIntro(_amountText(due)),
            'pay-back-intro',
          ),
        ),
        HelpDot(l10n.payBackAction, anchor: MoneyHelpAnchor.moneyPayBack),
      ],
    ),
    const FormGap(),
    AppAmountField(
      key: const ValueKey('pay-back-amount'),
      controller: _fields[amountField],
      fieldKey: amountField,
      label: l10n.payBackAmount,
      helper: l10n.payBackAmountHelp,
      currency: note.currency,
      allowNegative: false,
      onChanged: (_) => refresh(),
    ),
    const FormGap(),
    AppDateField(
      key: const ValueKey('pay-back-day'),
      label: l10n.payBackDay,
      fieldKey: dayField,
      value: _day.date,
      first: _noteDay,
      last: _today,
      pickerHelpText: l10n.payBackDay,
      onChanged: (read) => _day = read,
    ),
    const FormGap(),
    Text(l10n.payBackWay, style: Theme.of(_form.context).textTheme.titleSmall),
    const FormGap.small(),
    AppChoiceChips<RefundWay>(
      key: const ValueKey('pay-back-way'),
      selected: _way,
      // recorder-key-exempt: each choice below carries its key
      onSelected: (way) {
        _way = way;
        refresh();
      },
      choices: [
        for (final way in RefundWay.values)
          if (refundWayName(l10n, way) case final name?)
            AppChoice(
              value: way,
              label: name,
              key: ValueKey('pay-back-way-${way.wire}'),
            ),
      ],
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('pay-back-note'),
      controller: _fields[_noteField],
      label: l10n.payBackNote,
      maxLength: TextLimits.refundNote,
      maxLines: 2,
      counter: false,
    ),
    const FormGap(),
    _live(_outcomeText, 'pay-back-left'),
  ];

  /// What the entries lead to: no money for a part that is kept as credit, and
  /// what is still to be paid back afterwards. Empty while no amount is entered
  /// that could be given back.
  String _outcomeText(int due) {
    final cents = _amount.minor;
    if (_unknown || cents == null || cents <= 0 || cents > due) {
      return _keeps ? l10n.payBackKeepExplain : '';
    }
    final left = due - cents;
    return [
      if (_keeps) l10n.payBackKeepExplain,
      if (left == 0) l10n.payBackNothingLeft else l10n.payBackLeft(_amountText(left)),
    ].join(' ');
  }

  /// A sentence that follows the refund due while it is read again.
  Widget _live(String Function(int due) text, String key) => Consumer(
    builder: (context, ref, _) {
      ref
        ..watch(shownInvoicesProvider)
        ..watch(invoiceMatchesProvider);
      final words = text(_due);
      return words.isEmpty
          ? const SizedBox.shrink()
          : Text(words, key: ValueKey(key));
    },
  );
}
