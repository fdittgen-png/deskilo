// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that records a supplier's credit note: the supplier, the bill it corrects, the number and date of the paper, and
// what is taken back of each line, goods or part of their price.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart' show requestHeldElsewhere, serverAnswered;
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/linked_invoice_take_over.dart';
import '../../application/supplier_credit_note_start.dart';
import '../../domain/linked_invoice.dart';
import '../../domain/supplier_credit_note.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import '../own_decision_words.dart';
import 'linked_invoice_notes.dart';
import 'linked_invoice_parts.dart';
import 'linked_invoice_words.dart';
import 'supplier_credit_note_bills.dart';
import 'supplier_credit_note_lines.dart';
import 'supplier_order_defaults.dart';

/// A credit note that was recorded: its [id], and in words why it was not applied where that was asked and refused.
typedef RecordedCreditNote = ({String id, String? refusal});

/// Records a supplier's credit note, applies it when that was chosen, and says which; null when the form was left. [billId]
/// is the bill it corrects, for a form opened from that bill or its order; without one the supplier and the bill are chosen.
/// [delivered] is a credit note a linked business sent: its number, day and lines stand, and its save takes it over.
/// A refused save keeps the form and every entry, and a retry of the same entries never records a second note.
Future<RecordedCreditNote?> showSupplierCreditNoteForm(BuildContext context, String workspaceId, {String? billId, LinkedInvoiceTakeOver? delivered}) =>
    showTask<RecordedCreditNote>(
      context,
      size: TaskSize.wide,
      builder: (_) => _CreditNoteForm(workspaceId: workspaceId, billId: billId, delivered: delivered),
    );

class _CreditNoteForm extends ConsumerStatefulWidget {
  const _CreditNoteForm({required this.workspaceId, this.billId, this.delivered});

  final String workspaceId;
  final String? billId;

  /// The credit note of a linked business the form is filled from.
  final LinkedInvoiceTakeOver? delivered;

  @override
  ConsumerState<_CreditNoteForm> createState() => _CreditNoteFormState();
}

class _CreditNoteFormState extends ConsumerState<_CreditNoteForm> {
  late final _number = TextEditingController(text: widget.delivered?.shown.document.number);
  late DateRead _date = (date: DateTime.tryParse(_sent?.document.issueDate ?? '') ?? SupplierOrderDefaults.today(ref), problem: null);
  late String? _supplierId = _sent?.document.supplierId;

  /// What the linked business sent; null for a note typed from its paper.
  LinkedInvoiceEntry? get _sent => widget.delivered?.entry;

  /// Why it was not taken over, in words.
  String? _refusal;

  /// The bill chosen, and what was read of it; [_failure] says why it was not.
  late String? _billId = widget.billId;
  CreditNoteStart? _start;
  Object? _failure;
  var _lines = <CreditNoteLineEntry>[];

  /// The lines of a bill that was given up for another one, whose fields may still be on the page.
  final _gone = <CreditNoteLineEntry>[];

  /// Whether a save was refused for what is missing.
  bool _invalid = false;
  bool _busy = false;

  // The entries of the last attempt and the id they were sent under.
  String? _attempted;
  String _requestId = newRequestId();

  /// The note once it was saved; its entries are locked from then on, and a retry only applies it.
  String? _savedId;

  /// The id the note is applied under, the same for every retry.
  final _applyId = newRequestId();

  /// Shows [change].
  void _show(VoidCallback change) => setState(change);

  @override
  void initState() {
    super.initState();
    // the container is asked for, which the first build has to reach before
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted && _billId != null ? _read() : null);
  }

  @override
  void dispose() {
    _number.dispose();
    for (final l in [..._lines, ..._gone]) {
      l.dispose();
    }
    super.dispose();
  }

  /// Takes the bill [id], or lets another one be chosen.
  void _pick(String? id) {
    _show(() {
      _billId = id;
      _start = null;
      _gone.addAll(_lines);
      _lines = [];
    });
    if (id != null) unawaited(_read());
  }

  /// Reads the chosen bill and fills in what the note takes back.
  Future<void> _read() async {
    final id = _billId!;
    _show(() => _failure = null);
    try {
      final start = await readCreditNoteStart(ref, widget.workspaceId, id);
      if (!mounted || _billId != id) return;
      _show(() {
        _start = start;
        _supplierId = start.bill.summary.supplierId;
        _lines = [for (final l in start.lines) CreditNoteLineEntry(l)];
      });
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the bill of a credit note was not read', error: e, stackTrace: st);
      if (mounted && _billId == id) _show(() => _failure = e);
    }
  }

  /// The currency of the bill.
  String _currencyOf(CreditNoteStart start, AppFormat format) =>
      start.bill.summary.currency.isEmpty ? format.currencyCode : start.bill.summary.currency;

  /// The note as entered; null, and said in the form, while something is missing or refused.
  SupplierCreditNoteDraft? _draft(CreditNoteStart start, AppFormat format) {
    final currency = _currencyOf(start, format);
    final lines = switch (_sent) {
      final sent? => creditedLinesOf(start.bill, sent),
      null => [for (final l in _lines) ?l.draft(format, currency)],
    };
    if (_number.text.trim().isEmpty ||
        _date.date == null ||
        _date.problem != null ||
        lines.isEmpty ||
        (_sent == null && _lines.any((l) => l.problem(format, currency) != null))) {
      return null;
    }
    return SupplierCreditNoteDraft.forBill(
      start.bill,
      lines: lines,
      reference: widget.delivered?.numberOf(_number.text.trim()) ?? _number.text.trim(),
      date: _date.date,
      businessCurrency: format.currencyCode,
      exchangeRate: start.rate,
    );
  }

  /// Saves the note, applies it when [apply], and closes the form. An answer that got lost keeps the form open, and the retry
  /// sends the same requests again.
  Future<void> _save({required bool apply}) async {
    final start = _start;
    if (_busy || start == null) return;
    final draft = _draft(start, appFormatOf(context));
    if (draft == null) return _show(() => _invalid = true);
    _show(() {
      _busy = true;
      _refusal = null;
    });
    if (_savedId == null) await _saveDraft(draft);
    final id = _savedId;
    if (!mounted) return;
    if (id == null) return _show(() => _busy = false);
    final (:closes, :refusal) = apply ? await _apply(id) : (closes: true, refusal: null);
    if (!mounted) return;
    if (closes) return Navigator.of(context).pop((id: id, refusal: refusal));
    _show(() => _busy = false);
  }

  /// Applies the saved note [id]: whether the form is done, and the server's refusal in words.
  Future<({bool closes, String? refusal})> _apply(String id) async {
    final l10n = context.l10n;
    final saves = SavedTables(ref, const ['purchase_documents']);
    String? refusal;
    final answered = await runGuarded(
      context,
      domain: 'money',
      message: 'credit note application failed',
      requestId: _applyId,
      errorText: l10n.purchasesCreditRefused,
      action: () async {
        try {
          await ref.read(purchaseCommandProvider).applySavedCreditNote(widget.workspaceId, id, _applyId);
        } on Object catch (e, st) {
          // without an answer the note may be applied: the form stays, and the same request is sent again
          if (!serverAnswered(e) || requestHeldElsewhere(e)) rethrow;
          TraceLogger.instance.warn('money', 'a saved credit note was not applied', error: e, stackTrace: st);
          refusal = guardedFailureText(l10n, e, otherwise: l10n.purchasesCreditRefused);
        }
      },
    );
    if (answered) await saves.readAgain();
    return (closes: answered, refusal: refusal);
  }

  /// Saves [draft] and keeps its id.
  Future<void> _saveDraft(SupplierCreditNoteDraft draft) async {
    // the same entries keep their id, so that a lost answer is replayed and not recorded twice
    final sent = jsonEncode(draft.toPayload());
    if (_attempted != null && _attempted != sent) _requestId = newRequestId();
    _attempted = sent;
    final saves = SavedTables(ref, const ['purchase_documents']);
    String? id;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'credit note save failed',
      requestId: _requestId,
      errorText: context.l10n.supplierCreditNoteRefused,
      action: () async {
        final delivered = widget.delivered;
        if (delivered == null) {
          id = await ref.read(purchaseCommandProvider).saveCreditNote(widget.workspaceId, _requestId, draft);
          return;
        }
        try {
          id = (await delivered.send(draft)).purchaseId;
        } on Object catch (e, st) {
          if (!serverAnswered(e)) rethrow;
          TraceLogger.instance.warn('money', 'a delivered credit note was not taken over', error: e, stackTrace: st);
          if (mounted) _refusal = linkedInvoiceRefusal(context.l10n, e);
        }
      },
    );
    if (ok) _savedId = id;
    if (ok) await saves.readAgain();
  }

  /// What the note comes to as entered; 0 while a line cannot be read.
  int _cents(CreditNoteStart start, AppFormat format) =>
      _lines.fold(0, (sum, l) => sum + (l.draft(format, _currencyOf(start, format))?.grossCents ?? 0));

  /// Builds [builder] with whether the person may apply the note as entered, again after every key.
  Widget _asEntered(CreditNoteStart start, Widget Function(BuildContext context, {required bool mayApply}) builder) => ListenableBuilder(
    listenable: Listenable.merge([for (final l in _lines) l.changes]),
    builder: (context, _) =>
        builder(context, mayApply: start.bill.creditNoteRule?.mayApply(_cents(start, appFormatOf(context))) ?? false),
  );

  /// Who can apply the note, for a person who may not.
  Widget _waits(CreditNoteStart start) => _asEntered(start, (context, {required mayApply}) {
    final rule = start.bill.creditNoteRule;
    if (mayApply || rule == null) return const SizedBox.shrink();
    final who = decisionPeople(context.l10n, rule.waits, filming: ref.watch(recordingPrivacyProvider));
    return Text(
      who.isEmpty ? context.l10n.supplierCreditNoteWaits : context.l10n.supplierCreditNoteWaitsWho(who),
      key: const ValueKey('credit-note-waits'),
    );
  });

  /// Saves the draft alone, and beside it saves and applies the note for a person who may.
  Widget _saveButtons(CreditNoteStart? start) {
    if (start == null) return const SizedBox.shrink();
    if (_sent != null) {
      // taking it over records it; it is applied from its own page, by a person
      return FilledButton(
        key: const ValueKey('credit-note-save'),
        onPressed: _busy ? null : () => _save(apply: false),
        child: Text(context.l10n.linkedInvoiceTakeOver),
      );
    }
    return _asEntered(start, (context, {required mayApply}) {
      final l10n = context.l10n;
      final draft = _busy ? null : () => _save(apply: false);
      const draftKey = ValueKey('credit-note-save');
      if (!mayApply) return FilledButton(key: draftKey, onPressed: draft, child: Text(l10n.purchasesSave));
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        alignment: WrapAlignment.end,
        children: [
          OutlinedButton(key: draftKey, onPressed: draft, child: Text(l10n.purchasesSave)),
          FilledButton(
            key: const ValueKey('credit-note-apply'),
            onPressed: _busy ? null : () => _save(apply: true),
            child: Text(l10n.supplierCreditNoteSaveApply),
          ),
        ],
      );
    });
  }

  /// The supplier and its bills, while no bill is chosen.
  List<Widget> _choice() {
    final l10n = context.l10n;
    final purchases = ref.watch(purchasesProvider(widget.workspaceId));
    final keep = ref.watch(keepsShownPeopleProvider);
    final payables = ref.watch(payablesProvider(widget.workspaceId)).shownRead(keep: keep);
    final suppliers = ref.watch(suppliersProvider(widget.workspaceId)).shownRead(keep: keep);
    final standIn = ReadsAnswer.of([purchases, payables, suppliers]).standIn(
      onRetry: () => ref
        ..invalidate(purchasesProvider(widget.workspaceId))
        ..invalidate(payablesProvider(widget.workspaceId))
        ..invalidate(suppliersProvider(widget.workspaceId)),
    );
    if (standIn != null) return [standIn];
    final (:open, :paid) = correctableBills(purchases.requireValue, payables.requireValue, supplierId: _supplierId);
    return [
      if (widget.delivered?.shown case final sent?)
        Text(
          sent.creditedNumber.isEmpty ? l10n.linkedInvoiceCreditNoBill : l10n.linkedInvoiceCreditBillMissing(sent.creditedNumber),
          key: const ValueKey('linked-credit-bill-missing'),
        )
      else AppDropdownField<String?>(
        key: const ValueKey('credit-note-supplier'),
        value: _supplierId,
        label: l10n.purchasesSupplier,
        items: [
          for (final s in suppliers.requireValue)
            if (s.isActive || s.id == _supplierId) (s.id, s.name),
        ],
        onChanged: (id) => _show(() => _supplierId = id),
      ),
      if (_supplierId != null) ...[
        const FormGap(),
        Text(l10n.supplierCreditNoteBillPick, style: Theme.of(context).textTheme.titleMedium),
        CreditNoteBillList(
          open: open,
          paid: paid,
          // recorder-key-exempt: a data callback; each bill is keyed.
          onPick: _pick,
        ),
      ],
    ];
  }

  /// The paper and what it takes back, once the bill was read.
  List<Widget> _note(CreditNoteStart start) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final billDay = start.bill.summary.originalDate;
    final day = _date.date;
    final early = billDay != null && day != null && day.isBefore(billDay);
    return [
      Text(
        l10n.supplierCreditNoteForBill(start.bill.summary.reference),
        key: const ValueKey('credit-note-for-bill'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (start.bill.supplierName case final name?) Text(name),
      if (widget.billId == null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('credit-note-other-bill'),
            onPressed: _busy ? null : () => _pick(null),
            child: Text(l10n.supplierCreditNoteOtherBill),
          ),
        ),
      const FormGap(),
      ListenableBuilder(
        listenable: _number,
        builder: (context, _) => AppTextField(
          key: const ValueKey('credit-note-number'),
          controller: _number,
          label: l10n.supplierCreditNoteNumber,
          maxLength: TextLimits.purchaseReference,
          textInputAction: TextInputAction.next,
          error: _invalid && _number.text.trim().isEmpty ? l10n.supplierCreditNoteNumberMissing : null,
        ),
      ),
      const FormGap(),
      AppDateField(
        key: const ValueKey('credit-note-date'),
        label: l10n.supplierCreditNoteDate,
        isRequired: true,
        value: _date.date,
        pickerHelpText: l10n.purchasesPickDate,
        showProblem: _invalid,
        onChanged: (date) => _show(() => _date = date),
      ),
      if (early)
        Text(
          l10n.supplierCreditNoteDateBefore(format.dates(DateShape.date).format(billDay)),
          key: const ValueKey('credit-note-date-before'),
        ),
      const FormGap.large(),
      FormSection(
        title: l10n.supplierCreditNoteLines,
        children: [
          if (widget.delivered?.shown case final sent?) LinkedInvoiceLines(entry: sent) else SupplierCreditNoteLines(
            key: ObjectKey(start),
            lines: _lines,
            currency: _currencyOf(start, format),
            owedCents: start.owedCents,
            nothing: _invalid,
          ),
        ],
      ),
      if (_sent == null) _waits(start),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  /// The [fields] of the note, closed to every change while it is sent and once it was saved.
  Widget _locked(List<Widget> fields) {
    final locked = _busy || _savedId != null;
    return IgnorePointer(
      ignoring: locked,
      child: ExcludeFocus(
        excluding: locked,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: fields),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final start = _start;
    final saved = _savedId;
    return TaskChoice(
      title: l10n.supplierCreditNoteTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_refusal case final why?) LinkedInvoiceRefusalText(why),
          if (widget.delivered case final d?)
            LinkedInvoiceNotes(workspaceId: widget.workspaceId, entry: d.shown),
          if (_billId == null)
            ..._choice()
          else if (_failure case final error?)
            ReadFailureBanner(error: error, retryKey: const ValueKey('credit-note-retry'), onRetry: _read)
          else if (start == null)
            const LoadingView()
          else
            _locked(_note(start)),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('credit-note-cancel'),
          // a note that was saved is shown, not forgotten
          onPressed: () => Navigator.of(context).pop(saved == null ? null : (id: saved, refusal: null)),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        _saveButtons(start),
      ],
    );
  }
}
