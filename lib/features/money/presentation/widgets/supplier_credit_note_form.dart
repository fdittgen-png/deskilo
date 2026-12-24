// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that records a supplier's credit note: the supplier, the bill it corrects, the number and date of the paper, and
// what is taken back of each line.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/supplier_credit_note_start.dart';
import '../../domain/supplier_credit_note.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import 'supplier_credit_note_bills.dart';
import 'supplier_credit_note_lines.dart';
import 'supplier_order_defaults.dart';

/// Records a supplier's credit note as a draft and gives its id; null when the form was left. [billId] is the bill it
/// corrects, for a form opened from that bill or its order; without one the supplier and the bill are chosen. A refused save
/// keeps the form and every entry, and a retry of the same entries never records a second note.
Future<String?> showSupplierCreditNoteForm(BuildContext context, String workspaceId, {String? billId}) => showTask<String>(
  context,
  size: TaskSize.wide,
  builder: (_) => _CreditNoteForm(workspaceId: workspaceId, billId: billId),
);

class _CreditNoteForm extends ConsumerStatefulWidget {
  const _CreditNoteForm({required this.workspaceId, this.billId});

  final String workspaceId;
  final String? billId;

  @override
  ConsumerState<_CreditNoteForm> createState() => _CreditNoteFormState();
}

class _CreditNoteFormState extends ConsumerState<_CreditNoteForm> {
  final _number = TextEditingController();
  late DateRead _date = (date: SupplierOrderDefaults.today(ref), problem: null);
  String? _supplierId;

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
    final lines = [for (final l in _lines) ?l.draft(format, currency)];
    if (_number.text.trim().isEmpty ||
        _date.date == null ||
        _date.problem != null ||
        lines.isEmpty ||
        _lines.any((l) => l.problem(format, currency) != null)) {
      return null;
    }
    return SupplierCreditNoteDraft.forBill(
      start.bill,
      lines: lines,
      reference: _number.text.trim(),
      date: _date.date,
      businessCurrency: format.currencyCode,
      exchangeRate: start.rate,
    );
  }

  /// Saves the note as a draft and closes the form with its id.
  Future<void> _save() async {
    final start = _start;
    if (_busy || start == null) return;
    final draft = _draft(start, appFormatOf(context));
    if (draft == null) return _show(() => _invalid = true);
    // the same entries keep their id, so that a lost answer is replayed and not recorded twice
    final sent = jsonEncode(draft.toPayload());
    if (_attempted != null && _attempted != sent) _requestId = newRequestId();
    _attempted = sent;
    _show(() => _busy = true);
    final navigator = Navigator.of(context);
    final saves = SavedTables(ref, const ['purchase_documents']);
    String? id;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'credit note save failed',
      requestId: _requestId,
      errorText: context.l10n.supplierCreditNoteRefused,
      action: () async {
        id = await ref.read(purchaseCommandProvider).saveCreditNote(widget.workspaceId, _requestId, draft);
      },
    );
    if (ok) await saves.readAgain();
    if (!mounted) return;
    if (ok && id != null) return navigator.pop(id);
    _show(() => _busy = false);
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
      AppDropdownField<String?>(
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
          SupplierCreditNoteLines(
            key: ObjectKey(start),
            lines: _lines,
            currency: _currencyOf(start, format),
            owedCents: start.owedCents,
            nothing: _invalid,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final start = _start;
    return TaskChoice(
      title: l10n.supplierCreditNoteTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_billId == null)
            ..._choice()
          else if (_failure case final error?)
            ReadFailureBanner(error: error, retryKey: const ValueKey('credit-note-retry'), onRetry: _read)
          else if (start == null)
            const LoadingView()
          else
            ..._note(start),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('credit-note-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('credit-note-save'),
          onPressed: _busy || start == null ? null : _save,
          child: Text(l10n.purchasesSave),
        ),
      ],
    );
  }
}
