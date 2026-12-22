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
import 'dart:convert';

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
import '../../domain/billing_customer.dart';
import '../../domain/customer_quote.dart';
import '../../domain/line_numbering.dart';
import '../../domain/standalone_invoice.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/customer_quote_providers.dart';
import '../../providers/line_price_provider.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart' show paymentTermProfilesOnProvider;
import '../quotes/draft_lines_summary.dart';
import '../quotes/quote_line_fields.dart';
import '../quotes/quote_text.dart';
import '../standalone/document_composer.dart';
import '../standalone/line_pricing.dart';
import '../standalone/numbered_lines.dart';
import '../widgets/document_handover_field.dart';
import 'money_view_data.dart';

class CustomerQuoteEditorScreen extends ConsumerStatefulWidget {
  const CustomerQuoteEditorScreen({super.key, required this.quoteId});

  /// The quote being edited, or `new`.
  final String quoteId;

  @override
  ConsumerState<CustomerQuoteEditorScreen> createState() => _EditorState();
}

/// What the editor holds: the fields of the working draft, the quote and draft
/// version it edits (null until the first save of a new quote) and where the
/// save stands. A change tells its listeners; the screen rebuilds from it.
class _QuoteForm extends ChangeNotifier {
  _QuoteForm(this.quoteId);

  final doc = CommercialDocumentDraft();

  /// The day the customer wants the whole quote by; null: each line may have its own.
  DateTime? wantedOn;

  /// How the goods change hands and where they go.
  DocumentHandover handover = const DocumentHandover();
  String? quoteId;
  int? version;
  int? revision;
  bool loaded = false;
  bool busy = false;
  String? said;

  /// Tells the screen something changed.
  void changed() => notifyListeners();

  /// Takes the working draft of [quote] into the form (once), without telling
  /// anyone: it runs while the screen builds.
  void load(CustomerQuote quote) {
    loaded = true;
    final draft = quote.draft;
    if (draft == null) return;
    doc
      ..subject = quote.subjectId
      ..startDate = draft.issuedOn
      ..endDate = draft.validUntil
      ..termsProfileId = draft.paymentTermProfileId;
    wantedOn = draft.header.requestedOn;
    handover = draft.header.handover;
    doc.reference.text = draft.buyerReference;
    doc.order.text = draft.purchaseOrder;
    doc.notes.text = draft.notes;
    version = draft.draftVersion;
    revision = draft.revision;
    doc.replaceLines(draft.lines);
    // #4996 -- the lines read in the order of their numbers; a line without one is numbered
    if (doc.numberStep case final step?) doc.startNumbering(step);
  }

  /// The draft as the server takes it; [namesTerms] while the business keeps payment-term profiles (#4712).
  QuoteDraftInput? input(BuildContext context, {required bool namesTerms}) {
    final subject = doc.subject;
    if (subject == null) return null;
    return QuoteDraftInput(
      subjectId: subject,
      issuedOn: doc.startDate,
      validUntil: doc.endDate,
      buyerReference: doc.referenceText,
      purchaseOrder: doc.orderText,
      notes: doc.notesText,
      lines: doc.toLines(context),
      terms: namesTerms ? DocumentTerms(doc.termsProfileId) : null,
      header: QuoteHeader(requestedOn: wantedOn, handover: handover),
    );
  }

  /// #4817 -- what the form held when it was last loaded or saved: leaving with anything else asks first.
  String _clean = '';

  /// The draft as it stands, to compare (a line's identity, which a save hands out, is not an edit).
  String _print(BuildContext context) {
    final i = input(context, namesTerms: true);
    if (i == null) return '';
    return jsonEncode({
      'subject': i.subjectId,
      'issued': i.issuedOn?.toIso8601String(),
      'until': i.validUntil?.toIso8601String(),
      'reference': i.buyerReference,
      'order': i.purchaseOrder,
      'notes': i.notes,
      'terms': i.terms?.profileId,
      'header': i.header?.toWire(),
      'lines': [for (final l in i.lines) {...l.toDatedWire()}..remove('line_id')],
    });
  }

  /// The form as it stands is what was loaded or saved.
  void markClean(BuildContext context) => _clean = _print(context);

  /// The form holds edits that were never saved.
  bool dirty(BuildContext context) => _print(context) != _clean;

  @override
  void dispose() {
    doc.dispose();
    super.dispose();
  }
}

class _EditorState extends ConsumerState<CustomerQuoteEditorScreen> {
  late final _QuoteForm _form = _QuoteForm(_isNew ? null : widget.quoteId);

  bool get _isNew => widget.quoteId == newQuoteId;

  /// The configured prices of the lines, asked for the quote's customer and date.
  LinePricing? _pricing;

  /// What the last save changed in the prices shown, or that they could not be read back; null when nothing did.
  String? _pricesSaid;

  /// The configured prices of the lines of [workspaceId]'s quote, made once the draft is in the form.
  LinePricing _pricesOf(String workspaceId) => _pricing ??= LinePricing(
    read: (question) => ref.read(linePriceReaderProvider).linePrice(workspaceId, question),
    // a quote is in the business's currency
    // a quotation has no discount of its own
    document: () => (memberId: _form.doc.subject, onDate: _form.doc.startDate, currency: null, discount: null),
    format: () => appFormatOf(context),
    currency: ref.read(invoicingBusinessProvider).currency,
    changed: _form.changed,
  );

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
    _form.doc.sortByNumber();
    final input = _form.input(context, namesTerms: ref.read(paymentTermProfilesOnProvider));
    if (input == null) return false;
    final commands = ref.read(customerQuoteCommandProvider);
    final outcome = await commands.saveDraft(
      workspaceId,
      input: input,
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
        _form.doc
          ..takeLineIds(saved ?? const <StandaloneLine>[])
          // only once the server kept them: a refused save leaves each line the day entered for it
          ..giveLinesDay(input.header?.requestedOn);
        // the server chose the configured prices: they are shown, and said when they are not the ones shown before
        _pricesSaid = _pricesOf(workspaceId).afterSave(l10n, _form.doc.lines, saved);
        // the page's close now leads to the quote it made
        setState(() => _form.markClean(context));
        ref.invalidate(customerQuotesProvider(workspaceId));
        return true;
      case CommandRefused(refusal: Refusal(cause: final QuoteRefusal refusal)):
        _form
          ..said = quoteRefusalText(l10n, refusal)
          ..changed();
      case _:
        _form
          ..said = l10n.quoteUnreached
          ..changed();
    }
    return false;
  }

  Future<void> _saveDraft(String workspaceId) async {
    _form
      ..busy = true
      ..said = null
      ..changed();
    final ok = await _save(workspaceId);
    if (!mounted) return;
    _form
      ..busy = false
      ..said = ok ? _pricesSaid ?? context.l10n.quoteDraftSaved : _form.said
      ..changed();
  }

  Future<void> _send(String workspaceId) async {
    _form
      ..busy = true
      ..said = null
      ..changed();
    final ok = await _save(workspaceId);
    final id = _form.quoteId;
    final revision = _form.revision;
    final version = _form.version;
    // a quote is never sent at prices nobody saw: the person looks at them first
    final unseen = ok ? _pricesSaid : null;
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
        _form
          ..busy = false
          ..said = quoteRefusalText(l10n, refusal, format: appFormatOf(context))
          ..changed();
      case _:
        _form
          ..busy = false
          ..said = l10n.quoteUnreached
          ..changed();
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
        : ref.watch(customerQuoteProvider((workspaceId: id, quoteId: widget.quoteId)));
    // The working draft is taken before the page under it is built, so the
    // bar's actions and the fields say the same quote from the first frame.
    // #4414 kept: a guard on the draft taken, the failure is drawn below
    if (read != null && read.hasValue && !read.hasError) {
      _form
        ..load(read.requireValue)
        ..markClean(context);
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
        // the working draft is read once; edits are the form's from here on
        data: (quote) => _body(context, id, quote),
      );
    } else {
      body = _body(context, id, null);
    }
    // #4817 -- leaving with edits never saved asks first (Close, Back, a menu entry): the quote page's own Send would
    // otherwise send the draft as it was last saved
    // #4795 -- a long task: the form in its column, what the lines come to beside it at the desk
    return UnsavedChangesGuard(
      isDirty: () => _form.dirty(context),
      refreshOn: _form,
      child: LongTaskPage(
        wideForm: true,
        title: _isNew ? l10n.quoteNewTitle : l10n.quoteEditTitle,
        closeKey: const ValueKey('quote-editor-close'),
        fallbackAddress: switch (_form.quoteId) {
          final quoteId? => Routes.moneyQuote(quoteId),
          null => Routes.moneyQuotes,
        },
        summary: ListenableBuilder(listenable: _form, builder: (context, _) => _summary()),
        form: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: body),
            if (id != null) ListenableBuilder(listenable: _form, builder: (context, _) => _actions(context, id)),
          ],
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
            child: Text(said, key: const ValueKey('quote-said')),
          ),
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

  Widget _body(BuildContext context, String workspaceId, CustomerQuote? quote) {
    if (quote != null && !_form.loaded) {
      _form
        ..load(quote)
        ..markClean(context);
    }
    return ListenableBuilder(
      listenable: _form,
      builder: (context, _) => _fields(context, workspaceId),
    );
  }

  Widget _fields(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final locked = _form.busy;
    // empty-ok: no customer list means nothing to choose and the form says so
    final customers = ref.watch(billingCustomersProvider(workspaceId)).value ?? const <BillingParty>[]; // empty-ok: no customer list means nothing to choose
    final today = ref.watch(businessDayProvider);
    final validity = ref.watch(quoteValidityProvider);
    final doc = _form.doc;
    return ListView(
      padding: AppSpacing.mdAll,
      children: [
        DocumentComposer(
          key: const ValueKey('quote-composer'),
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
          // #4642 -- an archived customer is offered for nothing new; the quote's own stays named
          customers: [
            for (final c in customers)
              if (!c.archived || c.subjectId == doc.subject) (id: c.subjectId, name: c.displayName),
          ],
          startShown: doc.startOn(today),
          endShown: doc.endOn(today, validity.defaultEnd),
          locked: locked,
          // the configured prices are asked again when the customer or the date they depend on changed
          onChanged: () {
            _pricesOf(workspaceId).documentChanged(doc.lines);
            _form.changed();
          },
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
          // the day each line is wanted by, locked while the quote's own day is set, and where its goods go
          lineFields: (i, line) => QuoteLineFields(
            key: ValueKey('quote-line-$i-fields'),
            index: i,
            line: line,
            workspaceId: workspaceId,
            quote: (subjectId: doc.subject, wantedOn: _form.wantedOn, handover: _form.handover),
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
          onChanged: locked
              ? null
              : (handover) => _form
                  ..handover = handover
                  ..changed(),
        ),
        // #4817 -- the lines as entered and what they come to before VAT, while the quote is edited: beside the form at
        // the desk, after its fields below that
        if (!(LongTaskLayout.maybeOf(context)?.summaryBeside ?? false)) _summary(),
      ],
    );
  }
}
