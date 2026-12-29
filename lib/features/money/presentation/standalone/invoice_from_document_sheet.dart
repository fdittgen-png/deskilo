// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 3) -- invoicing a document that was agreed: an accepted quote, or
// (#4623 SO3) a confirmed order. The issuer states the service and due dates
// and CHECKS the invoice: the real issuer's own preview, set against what was
// agreed. An invoice that differs (the date, the customer's details or the tax
// facts moved) needs the issuer to say they reviewed exactly that preview; what
// cannot be issued yet is named. Then it is issued once: one document makes one
// invoice whatever the request, a second tap is the same attempt, and a lost
// answer is looked up in the document before anything is offered. The document
// gives the sheet its commands, its words and the keys of its controls.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_attempt.dart';
import '../../domain/customer_order.dart' show OrderRefusal;
import '../../domain/customer_quote.dart' show QuoteRefusal;
import '../../domain/payment_term_profile.dart';
import '../../domain/quote_conversion.dart';
import '../../domain/quote_deposit.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/money_providers.dart' show invoicesProvider;
import '../../providers/payment_term_profile_providers.dart';
import '../../providers/standalone_invoice_providers.dart';
import '../quotes/quote_deposit_hold.dart';
import '../widgets/goods_abroad_notice.dart';
import '../widgets/linked_delivery.dart';
import 'invoice_from_document.dart';
import 'previewed_document_card.dart';
import 'standalone_missing_text.dart';

export 'invoice_from_document.dart';

/// Opens the form over [source], as every form opens: a sheet on a phone, a dialog on a tablet, a side panel at the desk.
/// True when the document was invoiced and its invoice opened from here.
Future<bool> showInvoiceFromDocument(
  BuildContext context,
  InvoiceFromDocument source,
) async =>
    await showTask<bool>(
      context,
      size: TaskSize.standard,
      builder: (_) => _InvoiceFromDocumentSheet(source: source),
    ) ??
    false;

/// What the person has set on the sheet. Immutable: every step is a new state; the check, the issue and the answer that may not
/// come are the [IssueAttempt]'s.
@immutable
class _Invoicing {
  const _Invoicing({
    required this.serviceDate,
    required this.dueOn,
    this.reviewed = false,
    this.issued,
  });

  final DateTime serviceDate;
  final DateTime dueOn;
  final bool reviewed;
  final QuoteConverted? issued;

  /// The same invoicing for other dates: the checked invoice no longer stands.
  _Invoicing withDates({DateTime? serviceDate, DateTime? dueOn}) => _Invoicing(
    serviceDate: serviceDate ?? this.serviceDate,
    dueOn: dueOn ?? this.dueOn,
  );

  _Invoicing copy({bool? reviewed, QuoteConverted? issued}) => _Invoicing(
    serviceDate: serviceDate,
    dueOn: dueOn,
    reviewed: reviewed ?? this.reviewed,
    issued: issued ?? this.issued,
  );
}

class _InvoiceFromDocumentSheet extends ConsumerStatefulWidget {
  const _InvoiceFromDocumentSheet({required this.source});

  final InvoiceFromDocument source;

  @override
  ConsumerState<_InvoiceFromDocumentSheet> createState() =>
      _InvoiceFromDocumentState();
}

class _InvoiceFromDocumentState
    extends ConsumerState<_InvoiceFromDocumentSheet> {
  late final ValueNotifier<_Invoicing> _state;

  /// The one issue attempt: the checked invoice, what is missing, the request, an answer that did not come.
  late final _attempt = IssueAttempt<QuoteConversionPrep, QuoteConverted>(
    // recorder-key-exempt: a repaint callback of a state holder, not a control
    onChanged: () {
      if (mounted) setState(() {});
    },
  );

  InvoiceFromDocument get _source => widget.source;
  ValueKey<String> _key(String part) => ValueKey('${_source.keys}-$part');

  @override
  void initState() {
    super.initState();
    final today = ref.read(businessDayProvider);
    _state = ValueNotifier(_Invoicing(serviceDate: today, dueOn: _offeredDue(today)));
    // The business's calendar and the payment terms can arrive after the sheet opens: a date the person has not set follows
    // them, one the person set is never overwritten.
    void follow() {
      final c = _state.value;
      final today = ref.read(businessDayProvider);
      final service = _serviceTouched ? c.serviceDate : _suppliedOn ?? today;
      // goods that left earlier do not shorten the time to pay: the due date counts from today as before
      final due = _offeredDue(_serviceTouched ? service : today);
      _state.value = c.withDates(serviceDate: service, dueOn: _dueTouched ? c.dueOn : due);
    }

    if (_source.suppliedOn case final read?) unawaited(_proposeSupplied(read, follow));

    ref
      ..listenManual<DateTime>(businessDayProvider, (_, _) => follow())
      ..listenManual<int>(invoiceDueDaysProvider, (_, _) => follow())
      ..listenManual<PaymentTermProfile?>(invoiceTermsInForceProvider(_source.terms), (_, _) => follow());
  }

  /// #4862 -- the due date offered for [service]: after the payment terms in force, else the registered term days.
  DateTime _offeredDue(DateTime service) => offeredDueOn(
        service,
        ref.read(invoiceTermsInForceProvider(_source.terms)),
        days: ref.read(invoiceDueDaysProvider),
      );

  /// The day the goods left, once it is read.
  DateTime? _suppliedOn;

  /// Proposes the day [read] answers through [follow]. A day that cannot be read leaves today, which the person sees and may
  /// change; an invoice that was checked meanwhile keeps the day it was checked with.
  Future<void> _proposeSupplied(Future<DateTime?> Function(WidgetRef ref) read, void Function() follow) async {
    final day = await guardRead<DateTime?>(
      domain: 'money',
      message: 'the day of the delivery was not read for the invoice',
      read: () => read(ref),
      fallback: (_) => null,
    );
    if (day == null || !mounted || _attempt.busy || _attempt.basis != null) return;
    _suppliedOn = day;
    follow();
  }

  /// Whether the person has chosen a date: a chosen date is theirs, whatever arrives later.
  bool _serviceTouched = false;
  bool _dueTouched = false;

  @override
  void dispose() {
    _source.front?.dispose();
    _state.dispose();
    super.dispose();
  }

  void _set(_Invoicing next) => _state.value = next;

  /// A change of date makes the checked invoice stale: it is checked again.
  void _edit(_Invoicing next) {
    _set(next);
    _attempt.edited();
  }

  /// The invoice this document would make, as the attempt keeps it: the real issuer's own preview, set against what was agreed.
  Future<void> _check() async {
    if (!(_source.front?.complete() ?? true)) return;
    final s = _state.value;
    await _attempt.check(() async {
      final outcome = await _source.prepare(ref, s.serviceDate, s.dueOn);
      return switch (outcome) {
        CommandDone(:final value) => CommandDone((
          basis: value,
          document: _source.documentOf(value),
        )),
        CommandRefused(:final refusal) => CommandRefused(refusal),
        CommandUnreached(:final failure) => CommandUnreached(failure),
        CommandHeld(:final eventId) => CommandHeld(eventId),
      };
    });
    _set(_state.value.copy(reviewed: false));
  }

  /// Whether the invoice may be issued now: checked, nothing missing, and the review done when it differs from what was agreed.
  bool _canIssue(_Invoicing s) {
    final prep = _attempt.basis;
    final document = _attempt.document;
    return prep != null &&
        prep.issuable &&
        (document?.missing.isEmpty ?? false) &&
        (!prep.contextChanged || s.reviewed) &&
        !_attempt.busy &&
        !_attempt.isUnknown;
  }

  Future<void> _issue() async {
    final prep = _attempt.basis;
    if (prep == null || !_canIssue(_state.value)) return;
    _delivery = LinkedDeliveryRun(ref, context, _straight, _source.terms.workspaceId, customer: _source.terms.memberId);
    final outcome = await _attempt.issue(
      send: (requestId) => _source.issue(ref, prep, requestId),
      look: (requestId, unknown) => _source.look(ref, unknown),
    );
    _arrive(outcome);
  }

  /// Whether the invoice goes straight to a linked customer, and the delivery of the last press of Issue.
  late final _straight = LinkedDeliveryChoice.of(ref, _source.documentId);
  LinkedDeliveryRun? _delivery;

  Future<void> _look() async => _arrive(await _attempt.lookAgain());

  /// Where a settled answer leads: the invoice, or a word that a validation policy holds it.
  void _arrive(CommandOutcome<QuoteConverted>? outcome) {
    if (!mounted || outcome == null) return;
    _source.settled(ref);
    switch (outcome) {
      case CommandDone(:final value):
        if (_source.terms.memberId case final memberId?) unawaited(_delivery?.deliver({memberId: value.invoiceId}));
        // The page that opens next looks the invoice up in this list, which the menu's count keeps from before.
        ref.invalidate(invoicesProvider);
        // the invoice exists: nothing entered here is lost any more
        TaskSession.maybeOf(context)?.completed();
        _set(_state.value.copy(issued: value));
      case CommandHeld():
        AppSnack.info(context, context.l10n.validationSentForApproval);
      // the invoice moved under the review: it is checked again, never issued unseen (the attempt dropped the checked one)
      case CommandRefused() || CommandUnreached():
        _set(_state.value.copy(reviewed: false));
    }
  }

  /// What the document says about a check or an issue that did not go through, in its own words.
  String? _said(AppLocalizations l10n, InvoiceFromDocumentWords words) =>
      _source.refusalText(l10n, _attempt.refusal?.cause) ??
      (_attempt.stopped ? l10n.failureServerTooSlow : null) ??
      (_attempt.checkUnreached ? words.unreached : null);

  /// The facts the last check, or the refusal of an issue, named as missing.
  List<String> get _missing => switch (_attempt.refusal?.cause) {
    QuoteRefusal(:final missing) || OrderRefusal(:final missing) => missing,
    _ => _attempt.document?.missing ?? const [],
  };

  /// The deposit that holds this invoice up, and why; null when it does not, or when it is not read yet.
  ({DepositHold hold, QuoteDeposit deposit})? _held() {
    final hold = DepositHold.of(_missing);
    if (hold == null) return null;
    // what the check read stands beside what it found; after a refused issue the document is read again
    final deposit = _attempt.basis?.deposit ?? _source.deposit?.call(ref);
    return deposit == null ? null : (hold: hold, deposit: deposit);
  }

  /// Whether the invoice is refused because the VAT rate changed since its deposit. Said without the deposit's number, which
  /// the check does not name for an order without a quote.
  bool get _rateChanged =>
      (_attempt.basis?.depositRateChanged ?? false) && DepositHold.of(_missing) == DepositHold.exceeds;

  /// The invoice is checked again when the person comes back from the payment or the credit note of the deposit, or has
  /// supplied what its goods lacked.
  Future<void> _checkAgain() async {
    if (mounted && !_attempt.busy && !_attempt.isUnknown) await _check();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<_Invoicing>(
    valueListenable: _state,
    builder: (context, s, _) => SheetShell(
      title: _source.words(context.l10n).title,
      children: s.issued == null
          ? _steps(context, s)
          : _done(context, s.issued!),
    ),
  );

  List<Widget> _steps(BuildContext context, _Invoicing s) {
    final l10n = context.l10n;
    final words = _source.words(l10n);
    final rateChanged = _rateChanged;
    final held = rateChanged ? null : _held();
    // the deposit's own words say it all when nothing else is missing
    final saysAll = (rateChanged || held != null) && DepositHold.isAllOf(_missing);
    final said = saysAll ? null : _said(l10n, words);
    final prep = _attempt.basis;
    return [
      const FormGap(),
      Text(words.intro),
      const FormGap(),
      if (_source.front case final front?) ...[
        // recorder-key-exempt: the fields of the front name themselves; this only says that one changed
        front.build(context, enabled: !_attempt.busy, onChanged: () => _edit(_state.value.withDates())),
        const FormGap(),
      ],
      if (_source.serviceDated) ...[
      AppDateField(
        key: _key('service-date'),
        label: l10n.standaloneInvoiceServiceDate,
        value: s.serviceDate,
        enabled: !_attempt.busy,
        onChanged: (d) {
          _serviceTouched = true;
          _edit(s.withDates(serviceDate: d.date));
        },
      ),
      const FormGap(),
      ],
      AppDateField(
        key: _key('due-date'),
        label: l10n.standaloneInvoiceDueDate,
        value: s.dueOn,
        enabled: !_attempt.busy,
        onChanged: (d) {
          _dueTouched = true;
          _edit(s.withDates(dueOn: d.date));
        },
      ),
      const FormGap(),
      OutlinedButton(
        key: _key('check'),
        onPressed: _attempt.busy || _attempt.isUnknown ? null : _check,
        child: Text(l10n.quoteConvertCheck),
      ),
      GoodsAbroadNotice(
        document: _source.goods.document,
        // the invoice asks more than its document: what its check found missing is said here, with the way to it
        answer: _source.goods.answer(ref)?.forInvoice(_missing),
        // recorder-key-exempt: the notice's own buttons carry their keys
        onAnswered: () => unawaited(_checkAgain()),
      ),
      if (said != null) ...[const FormGap(), Text(said, key: _key('said'))],
      if (rateChanged) ...[const FormGap(), Text(l10n.depositHoldRateChanged, key: _key('deposit-rate-changed'))],
      if (held case (:final hold, :final deposit)?) ...[
        const FormGap(),
        QuoteDepositHold(
          hold: hold,
          deposit: deposit,
          keys: _source.keys,
          enabled: !_attempt.busy && !_attempt.isUnknown,
          onReturned: _checkAgain,
        ),
      ],
      if (_attempt.isUnknown) ...[
        const FormGap(),
        Text(words.unreached, key: _key('unknown')),
        TextButton(
          key: _key('look'),
          onPressed: _attempt.busy ? null : _look,
          child: Text(l10n.standaloneInvoiceLookAgain),
        ),
      ],
      if (prep != null) ..._preview(context, s, prep, words, missingSaid: saysAll),
    ];
  }

  List<Widget> _preview(
    BuildContext context,
    _Invoicing s,
    QuoteConversionPrep prep,
    InvoiceFromDocumentWords words, {
    required bool missingSaid,
  }) {
    final l10n = context.l10n;
    final money = personalFormatOf(context).moneyNamed(prep.currency);
    final document = _attempt.document;
    return [
      const FormGap(),
      Text(
        words.agreed(money.formatMinor(prep.acceptedTotalCents)),
        key: _key('accepted'),
      ),
      if (prep.wouldBeTotalCents case final would?)
        Text(
          l10n.quoteConvertWouldBe(money.formatMinor(would)),
          key: _key('would-be'),
        ),
      if (document != null && document.missing.isNotEmpty && !missingSaid) ...[
        const FormGap(),
        Text(
          l10n.quoteConvertMissing(
            standaloneMissingList(l10n, document.missing),
          ),
          key: _key('missing'),
        ),
      ],
      if (document != null && document.ready && !prep.contextChanged) ...[
        const FormGap(),
        PreviewedDocumentCard(key: _key('document'), preview: document),
      ],
      if (prep.contextChanged) ...[
        const FormGap(),
        Text(words.differs, key: _key('differs')),
        AppCheckbox(
          key: _key('reviewed'),
          value: s.reviewed,
          title: l10n.quoteConvertReviewed,
          onChanged: _attempt.busy
              ? null
              : (v) => _set(s.copy(reviewed: v)),
        ),
      ],
      LinkedDeliveryLine(
        workspaceId: _source.terms.workspaceId,
        memberId: _source.terms.memberId,
        choice: _straight,
        enabled: !_attempt.busy && !_attempt.isUnknown,
      ),
      const FormGap(),
      FilledButton(
        key: _key('issue'),
        onPressed: _canIssue(s) ? _issue : null,
        child: Text(l10n.quoteConvertIssue),
      ),
    ];
  }

  List<Widget> _done(BuildContext context, QuoteConverted done) {
    final l10n = context.l10n;
    final number = done.number;
    return [
      const FormGap(),
      Text(
        number == null || number.isEmpty
            ? l10n.quoteStatusConverted
            : l10n.quoteConvertDone(number),
        key: _key('done'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const FormGap(),
      FilledButton(
        key: _key('open'),
        onPressed: () {
          final router = GoRouter.of(context);
          Navigator.of(context).pop(true);
          router.go('/invoices/${done.invoiceId}');
        },
        child: Text(l10n.quoteConvertOpenInvoice),
      ),
    ];
  }
}
