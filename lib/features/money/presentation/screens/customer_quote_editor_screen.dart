// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the quote editor (`/money/quotes/:id/edit`, `new` for a new
// quote): the customer, the dates, the commercial terms and the lines of the
// working draft revision, saved at the version it was read. The lines are the
// composer's own (#4165): the server reads quantities and prices exactly and
// works the amounts out when the quote is sent, so the editor shows none. A
// draft is saved before it is sent; a stale save, an incomplete quote and a
// lost answer are each said, never swallowed.
// #4492 -- Save draft and Send stand in the bottom bar, as the actions of the
// quote's own page do, with what the last one answered above them: both stay
// in view however long the lines grow.
// #4795 -- a long task (LongTaskPage): the form in its column and, at the desk,
// what the lines come to beside it; on a phone that summary follows the fields.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/date_field.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../domain/customer_quote.dart';
import '../../domain/line_numbering.dart';
import '../../domain/standalone_invoice.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/customer_quote_providers.dart';
import '../../providers/line_price_provider.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart' show paymentTermProfilesOnProvider;
import '../quotes/draft_lines_summary.dart';
import '../quotes/quote_editor_form.dart';
import '../quotes/quote_line_fields.dart';
import '../quotes/quote_text.dart';
import '../standalone/document_composer.dart';
import '../standalone/document_lines_room.dart';
import '../standalone/line_asks.dart';
import '../standalone/line_pricing.dart';
import '../standalone/line_wanted_field.dart';
import '../standalone/no_draft_to_edit.dart';
import '../standalone/numbered_lines.dart';
import '../standalone/start_customer.dart';
import '../widgets/delivery_term_field.dart' show DeliveryTermStops;
import '../widgets/document_handover_field.dart';
import '../widgets/goods_abroad_form_notice.dart';
import '../widgets/seller_facts_way.dart';
import 'money_view_data.dart';

class CustomerQuoteEditorScreen extends ConsumerStatefulWidget {
  const CustomerQuoteEditorScreen({super.key, required this.quoteId, this.showMissing = false, this.customerId});

  /// The quote being edited, or `new`.
  final String quoteId;

  /// Whether the editor opens at the first part the draft still lacks.
  final bool showMissing;

  /// Whom a new quote starts for; null for nobody. A quote already made is never changed by it.
  final String? customerId;

  @override
  ConsumerState<CustomerQuoteEditorScreen> createState() => _EditorState();
}

class _EditorState extends ConsumerState<CustomerQuoteEditorScreen> {
  late final QuoteEditorForm _form = QuoteEditorForm(_isNew ? null : widget.quoteId);

  bool get _isNew => widget.quoteId == newQuoteId;

  /// The configured prices of the lines, asked for the quote's customer and date.
  LinePricing? _pricing;

  /// What the last save changed in the prices shown, or that they could not be read back; null when nothing did.
  String? _pricesSaid;

  /// The configured prices of the lines of [workspaceId]'s quote, made once the draft is in the form.
  LinePricing _pricesOf(String workspaceId) => _pricing ??= LinePricing(
    read: (question) => ref.read(draftLinePriceReaderProvider).linePrice(workspaceId, question),
    // a quote is in the business's currency
    // a quotation has no discount of its own
    document: () => (memberId: _form.doc.subject, onDate: _form.doc.startDate, currency: null, discount: null),
    format: () => appFormatOf(context),
    currency: ref.read(invoicingBusinessProvider).currency,
    changed: _form.changed,
  );

  /// Whether the form told of an edit before its first customer was chosen.
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _form.addListener(() => _touched = true);
  }

  /// Makes the new quote out to [customerId] as a choice by hand does. A form nobody touched counts as unchanged after
  /// it: closing it asks nothing.
  void _startFor(String workspaceId, String customerId) {
    final untouched = !_touched;
    _form.doc.subject = customerId;
    _pricesOf(workspaceId).documentChanged(_form.doc.lines);
    if (untouched) _form.markClean(context);
    _form.changed();
  }

  @override
  void dispose() {
    _pricing?.close();
    _form.dispose();
    super.dispose();
  }

  /// Saves the draft; true when the server kept it. Its line identities are
  /// read back so the next save keeps them.
  Future<bool> _save(String workspaceId) async {
    // #4996 -- a refused line number is said under its field; nothing is sent while one stands
    if (_form.doc.hasNumberProblem) {
      _form.said = context.l10n.lineNumberFix;
      return false;
    }
    if (_form.doc.termStops(context.l10n, _form.handover) case final said?) {
      _form.said = said;
      return false;
    }
    _form.doc.sortByNumber();
    final input = _form.input(context, namesTerms: ref.read(paymentTermProfilesOnProvider));
    if (input == null) return false;
    final commands = ref.read(customerQuoteCommandProvider);
    final outcome = await commands.saveDraft(
      workspaceId,
      input: input,
      first: _form.firstSave,
      quoteId: _form.quoteId,
      expectedVersion: _form.version,
    );
    if (!mounted) return false;
    final l10n = context.l10n;
    switch (outcome) {
      case CommandDone(:final value):
        _form
          ..quoteId = value.quoteId
          ..version = value.version
          ..revision = value.revision;
        final read = await commands.read(workspaceId, value.quoteId);
        if (!mounted) return false;
        final saved = read?.draft?.lines;
        _form.goodsSaid = read?.draft?.goodsAbroad?.said ?? _form.goodsSaid;
        _form.doc
          ..takeLineIds(saved ?? const <StandaloneLine>[])
          // only once the server kept them: a refused save leaves each line the day entered for it
          ..giveLinesDay(input.header?.requestedOn)
          ..takeMissing(read?.draft?.missing ?? value.missing, saved ?? const <StandaloneLine>[]);
        // the server chose the configured prices: they are shown, and said when they are not the ones shown before
        _pricesSaid = _pricesOf(workspaceId).afterSave(l10n, _form.doc.lines, saved);
        // the page's close now leads to the quote it made
        setState(() => _form.markClean(context));
        ref.invalidate(customerQuotesProvider(workspaceId));
        return true;
      case CommandRefused(refusal: Refusal(cause: final QuoteRefusal refusal)):
        _form.refused(_form.doc.refusalText(l10n, refusal.missing, () => quoteRefusalText(l10n, refusal)), quoteMissingFacts(refusal));
      case CommandUnreached(nothingDone: false) when _form.quoteId == null:
        _form.refused(l10n.requestUnanswered, const []); // no page yet to see where it stands: it is sent again from here
      case _:
        _form.refused(l10n.quoteUnreached, const []);
    }
    return false;
  }

  Future<void> _saveDraft(String workspaceId) async {
    _form.start();
    final ok = await _save(workspaceId);
    if (!mounted) return;
    _form
      ..busy = false
      ..said = ok
          ? [
              ?_pricesSaid,
              _form.doc.askSaid(context.l10n, context.l10n.draftSavedMissing) ??
                  (_pricesSaid == null ? context.l10n.quoteDraftSaved : ''),
            ].join(' ').trim()
          : _form.said
      ..changed();
  }

  Future<void> _send(String workspaceId) async {
    _form.start();
    final ok = await _save(workspaceId);
    final id = _form.quoteId;
    final revision = _form.revision;
    final version = _form.version;
    // a quote is never sent at prices nobody saw: the person looks at them first
    // nor while a part is missing: the server would refuse it, and the page says which
    final unseen = ok && mounted ? _form.doc.askSaid(context.l10n, context.l10n.quoteNotSentMissing) ?? _pricesSaid : null;
    if (!ok || unseen != null || id == null || revision == null || version == null) {
      if (mounted) {
        _form
          ..busy = false
          ..said = unseen ?? _form.said
          ..changed();
      }
      return;
    }
    final outcome = await ref.read(customerQuoteCommandProvider).send(
      workspaceId,
      id,
      revision: revision,
      version: version,
    );
    if (!mounted) return;
    final l10n = context.l10n;
    ref
      ..invalidate(customerQuotesProvider(workspaceId))
      ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: id)));
    switch (outcome) {
      case CommandDone():
        context.go(Routes.moneyQuote(id));
      case CommandRefused(refusal: Refusal(cause: final QuoteRefusal refusal)):
        _form.refused(quoteRefusalText(l10n, refusal, format: appFormatOf(context)), quoteMissingFacts(refusal));
      case _:
        _form.refused(l10n.quoteUnreached, const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    // #4996 -- the lines are numbered by the business's step from the first frame
    if (_form.doc.numberStep == null) _form.doc.startNumbering(lineNumberStep(ref.read(activeSettingsProvider)));
    final l10n = context.l10n;
    final id = MoneyViewData.gates(ref).workspace?.id;
    final read = id == null || _isNew || _form.loaded
        ? null
        // #5837 -- a quote that is being read again is waited for: the one before Amend has no draft yet
        : ref.watch(customerQuoteProvider((workspaceId: id, quoteId: widget.quoteId))).unwrapPrevious();
    // The working draft is taken before the page under it is built, so the
    // bar's actions and the fields say the same quote from the first frame.
    // #4414 kept: a guard on the draft taken, the failure is drawn below
    if (read != null && read.hasValue && !read.hasError) {
      _form
        ..load(read.requireValue, locale: appFormatOf(context).locale)
        ..markClean(context);
      if (_form.loaded && widget.showMissing) _form.doc.leadToMissingOnceBuilt();
    }
    Widget body;
    if (id == null) {
      body = const SizedBox.shrink();
    } else if (read != null && !_form.loaded) {
      body = AsyncReadBody(
        value: read,
        refusal: (e) => e is QuoteRefusal ? quoteRefusalText(l10n, e) : null,
        onRetry: () => ref.invalidate(
          customerQuoteProvider((workspaceId: id, quoteId: widget.quoteId)),
        ),
        data: (_) => NoDraftToEdit(
          key: const ValueKey('quote-no-draft'),
          says: l10n.quoteEditNoDraft,
          keyPrefix: 'quote',
          openLabel: l10n.quoteOpenQuote,
          address: Routes.moneyQuote(widget.quoteId),
        ),
      );
    } else {
      // the working draft is read once; edits are the form's from here on
      body = _body(context, id);
    }
    final ready = _isNew || _form.loaded;
    // #4817 -- leaving with edits never saved asks first (Close, Back, a menu entry): the quote page's own Send would
    // otherwise send the draft as it was last saved
    // #4795 -- a long task: the form in its column, what the lines come to beside it at the desk
    return UnsavedChangesGuard(
      isDirty: () => _form.dirty(context),
      refreshOn: _form,
      child: ListenableBuilder(
        listenable: _form,
        builder: (context, _) => LongTaskPage(
          wideForm: true,
          // what the lines come to stands beside them only where each keeps its one row
          formMinWidth: documentFormMinWidth(context, ref, _form.doc, ofDocument: _form.wantedOn),
          title: _isNew ? l10n.quoteNewTitle : l10n.quoteEditTitle,
          closeKey: const ValueKey('quote-editor-close'),
          fallbackAddress: switch (_form.quoteId) {
            final quoteId? => Routes.moneyQuote(quoteId),
            null => Routes.moneyQuotes,
          },
          summary: ready ? _summary() : null,
          form: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (id != null && _isNew)
                StartCustomer(
                  workspaceId: id,
                  customerId: widget.customerId,
                  isFree: () => _form.doc.subject == null,
                  // recorder-key-exempt: draws nothing
                  onChoose: (customer) => _startFor(id, customer),
                ),
              Expanded(child: body),
              if (id != null && ready) ListenableBuilder(listenable: _form, builder: (context, _) => _actions(context, id)),
            ],
          ),
        ),
      ),
    );
  }

  /// What the lines come to as entered, before VAT.
  Widget _summary() => DraftLinesSummary(
    draft: _form.doc,
    keyPrefix: 'quote',
    note: context.l10n.quoteAmountsOnSend,
    noteKey: const ValueKey('quote-amounts-on-send'),
  );

  /// Save draft and Send, the main one last, under what the last action
  /// answered. Neither is offered before the quote has a customer.
  Widget _actions(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final off = _form.busy || _form.doc.subject == null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_form.said case final said?)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.sm),
            child: RefusalWithSellerFacts(
              said: said,
              saidKey: const ValueKey('quote-said'),
              missing: _form.missing,
              // entered: the refusal no longer holds, and the quote can be sent again
              onFilled: () {
                if (mounted) _form.settled();
              },
            ),
          ),
        if (_form.said != null) LeadToMissing(draft: _form.doc, keyPrefix: 'quote'),
        BottomActionBar(
          actions: [
            OutlinedButton(
              key: const ValueKey('quote-save-draft'),
              onPressed: off ? null : () => unawaited(_saveDraft(workspaceId)),
              child: Text(l10n.quoteSaveDraft, textAlign: TextAlign.center),
            ),
            FilledButton(
              key: const ValueKey('quote-send-now'),
              onPressed: off ? null : () => unawaited(_send(workspaceId)),
              child: Text(l10n.quoteSend, textAlign: TextAlign.center),
            ),
          ],
        ),
      ],
    );
  }

  Widget _body(BuildContext context, String workspaceId) =>
      ListenableBuilder(listenable: _form, builder: (context, _) => _fields(context, workspaceId));

  Widget _fields(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final locked = _form.busy;
    final today = ref.watch(businessDayProvider);
    final validity = ref.watch(quoteValidityProvider);
    final doc = _form.doc;
    // built whole, so a message can lead to a line that is out of view
    return SingleChildScrollView(
      padding: AppSpacing.mdAll,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DocumentComposer(
          key: const ValueKey('quote-composer'),
          findsCustomerCodes: true,
          workspaceId: workspaceId,
          draft: doc,
          words: DocumentComposerWords(
            keyPrefix: 'quote',
            customerHint: l10n.quoteChooseCustomer,
            startLabel: l10n.quoteFieldIssuedOn,
            startKey: 'quote-issued-on',
            endLabel: l10n.quoteFieldValidUntil,
            endKey: 'quote-valid-until',
            referenceLabel: l10n.quoteFieldReference,
            orderLabel: l10n.quoteFieldOrder,
            notesLabel: l10n.quoteFieldNotes,
            noCustomers: l10n.quoteNoCustomers,
          ),
          startShown: doc.startOn(today),
          endShown: doc.endOn(today, validity.defaultEnd),
          locked: locked,
          // the configured prices are asked again when the customer or the date they depend on changed
          onChanged: () {
            _pricesOf(workspaceId).documentChanged(doc.lines);
            _form.changed();
          },
          // a quote says nothing of its own here: its customer's word holds
          charges: (own: null),
          pricing: _pricesOf(workspaceId),
          lineFacts: (line) =>
              _pricesOf(workspaceId).facts(l10n, line, key: 'quote-line-${doc.lines.indexOf(line)}-price-source'),
          dateField: AppDateField(
            key: const ValueKey('quote-wanted-by'),
            label: l10n.orderFieldRequestedOn,
            value: _form.wantedOn,
            enabled: !locked,
            onChanged: (d) => _form
              ..wantedOn = d.date
              ..changed(),
          ),
          // the day each line is wanted by, locked while the quote's own day is set
          lineDay: (
            ofDocument: _form.wantedOn,
            field: (i, line) => LineWantedField(
              key: ValueKey('quote-line-$i-wanted-by'),
              line: line,
              fieldKey: 'quote-line-$i-wanted-by-field',
              documentDay: _form.wantedOn,
              lockedReason: l10n.quoteLineDateSetByQuote,
              locked: locked,
              onChanged: _form.changed,
            ),
          ),
          // where the goods of a line go
          lineFields: (i, line) => line.itemId == null ? null : QuoteLineFields(
            key: ValueKey('quote-line-$i-fields'),
            index: i,
            line: line,
            workspaceId: workspaceId,
            quote: (subjectId: doc.subject, handover: _form.handover),
            locked: locked,
            onChanged: _form.changed,
          ),
        ),
        DocumentHandoverField(
          key: const ValueKey('quote-handover-field'),
          workspaceId: workspaceId,
          subjectId: doc.subject,
          handover: _form.handover,
          isNew: _form.version == null,
          termRefused: doc.termRefused,
          onChanged: locked
              ? null
              : (handover) => _form
                  ..handover = handover
                  ..changed(),
        ),
        GoodsAbroadFormNotice(
          key: const ValueKey('quote-goods-abroad'),
          workspaceId: workspaceId,
          subjectId: doc.subject,
          lines: doc.toLines(context),
          handover: _form.handover,
          isOrder: false,
          isNew: _form.version == null,
          said: _form.goodsSaid,
          documentId: _form.quoteId == newQuoteId ? null : _form.quoteId,
          onHandover: locked
              ? null
              : (handover) => _form
                  ..handover = handover
                  ..changed(),
        ),
        // #4817 -- the lines as entered and what they come to before VAT, while the quote is edited: beside the form at
        // the desk, after its fields below that
        if (!(LongTaskLayout.maybeOf(context)?.summaryBeside ?? false)) _summary(),
      ]),
    );
  }
}
