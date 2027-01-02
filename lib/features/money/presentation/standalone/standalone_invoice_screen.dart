// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- the composer of a standalone customer invoice
// (`/invoicing/standalone/new`): choose the customer, enter the lines, check
// the invoice the SERVER would freeze, confirm and issue it, open the stored
// original. The draft is kept across a resize, a refusal and an unknown
// answer; an issue is sent once under its request id and a lost answer is
// looked up, never resent blindly. Nothing here computes an amount.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/backend/open_requests.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/issue_attempt.dart';
import '../../application/issue_standalone_invoice.dart';
import '../../domain/payment_term_profile.dart';
import '../../domain/rental_invoice_request.dart';
import '../../domain/rental_invoiced_refusal_from_json.dart';
import '../../domain/service_fulfilment.dart';
import '../../domain/standalone_invoice.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/line_price_provider.dart';
import '../../providers/money_providers.dart'
    show invoicesProvider, invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart'
    show InvoiceTermsKey, invoiceTermsInForceProvider, paymentTermProfilesOnProvider;
import '../../providers/rental_charge_providers.dart' show rentalsToInvoiceProvider;
import '../../providers/service_fulfilment_providers.dart';
import '../../providers/standalone_invoice_providers.dart';
import '../invoicing/invoicing_customer_actions.dart' show invoicesPath;
import '../widgets/linked_delivery.dart';
import '../widgets/seller_facts_way.dart';
import 'document_buyer.dart';
import 'document_composer.dart';
import 'free_invoice_goods_notice.dart';
import 'line_asks.dart';
import 'line_pricing.dart';
import 'line_unit_text.dart';
import 'previewed_document_card.dart';
import 'rental_invoiced_banner.dart';
import 'rental_offer.dart';
import 'rental_take_over.dart';
import 'standalone_invoice_actions.dart';
import 'standalone_invoice_bar.dart';
import 'standalone_line_form.dart';
import 'standalone_missing_text.dart';
import 'start_customer.dart';

class StandaloneInvoiceScreen extends ConsumerStatefulWidget {
  const StandaloneInvoiceScreen({super.key, this.engagementId, this.projectDraft, this.rentals, this.customerId});

  /// The invoice the address [uri] asks for. Another address is another invoice, also when this page is already open;
  /// a customer alone only starts a new one, and leaves the one begun as it is.
  StandaloneInvoiceScreen.at(Uri uri)
    : engagementId = uri.queryParameters[engagementQuery],
      rentals = RentalInvoiceRequest.of(uri.queryParametersAll),
      projectDraft = null,
      customerId = uri.queryParameters[customerQuery],
      super(key: ValueKey(uri.queryParameters.keys.every((k) => k == customerQuery) ? '' : uri.query));

  /// Whom a new invoice starts for; null for nobody. The rentals and the engagement name their own customer.
  final String? customerId;
  final Map<String, Object?>? projectDraft;

  /// #4636 -- the direct engagement this invoice bills: its customer and its line are written in, and the issued line is
  /// linked to it.
  final String? engagementId;

  /// The rentals this invoice is opened for: it is a finished draft of them once they are read. Null: an empty invoice.
  final RentalInvoiceRequest? rentals;

  /// The query parameter that names [engagementId] in the page's address.
  static const engagementQuery = 'engagement';

  @override
  ConsumerState<StandaloneInvoiceScreen> createState() => _State();
}

class _State extends ConsumerState<StandaloneInvoiceScreen> {
  StandaloneSaved? _projectBasis;

  /// The save that makes a new draft, asked for again by its request while its answer is missing.
  final _firstSave = FirstSave<StandaloneDraft, CheckedDraft>((draft) => draft.content);
  final _doc = CommercialDocumentDraft();

  /// The one issue attempt: the checked invoice, what is missing, the request, an answer that did not come.
  late final IssueAttempt<StandaloneSaved, StandaloneIssued> _attempt = IssueAttempt(
    // recorder-key-exempt: a repaint callback of a state holder, not a control
    onChanged: () {
      if (!mounted) return;
      setState(() {});
      _rentals.arrived();
    },
    keysOf: standaloneRefusalKeys,
  );

  /// The open rentals of the customer: those the invoice is opened for, or those offered once a customer is chosen.
  late final RentalTakeOver _rentals = RentalTakeOver(
    ref: ref,
    draft: _doc,
    locked: () => _attempt.busy || _attempt.isUnknown,
    repaint: _attempt.onChanged,
    edited: _edited,
    // recorder-key-exempt: a callback of a state holder, not a control
    filled: () => unawaited(_check(ref.read(invoicingBusinessProvider).id)),
  );

  /// #4636 -- the engagement being invoiced, once read, and the line written from it.
  ServiceFulfilment? _engagement;
  StandaloneLineForm? _billing;

  /// Whether the engagement is still being read: the composer waits, so its customer field opens on that customer.
  bool _waiting = false;

  /// The prices once a line was shown; null on a screen that never got that far, which has none to close.
  LinePricing? _pricing;

  /// The configured prices of the lines, asked for the invoice's customer and its service date.
  LinePricing get _prices => _pricing ??= LinePricing(
    read: (question) =>
        ref.read(linePriceReaderProvider).linePrice(ref.read(invoicingBusinessProvider).id, question),
    document: () => (memberId: _doc.subject, onDate: _doc.startDate, currency: null, discount: null),
    format: () => appFormatOf(context),
    currency: ref.read(invoicingBusinessProvider).currency,
    changed: _priceArrived,
  );

  /// Whether a price arrived while the invoice was being checked: the answer is then of the lines before it.
  bool _priceMoved = false;

  @override
  void initState() {
    super.initState();
    final raw = widget.projectDraft;
    if (raw != null) {
      final project = StandaloneProjectDraft.fromJson(raw);
      _projectBasis = project.saved;
      _doc
        ..subject = project.customer
        ..startDate = project.day
        ..endDate = project.due
        ..replaceLines(project.saved.lines, locale: appFormatOf(context).locale);
      _doc.reference.text = project.reference;
      _doc.order.text = project.order;
      // a saved line does not say where its price comes from: it is the one agreed on, and stays
      for (final line in _doc.lines) {
        if (line.sells) line.priced = LinePrice.manual;
      }
      return;
    }
    final id = widget.engagementId;
    if (id == null) return _rentals.start(widget.rentals);
    _waiting = true;
    final workspaceId = ref.read(invoicingBusinessProvider).id;
    ref.listenManual(serviceFulfilmentProvider((workspaceId: workspaceId, fulfilmentId: id)), (_, next) {
      if (!_waiting) return;
      switch (next) {
        case AsyncData(:final value):
          setState(() => _from(value));
        // #4414 kept: steers the composer only; an engagement not read leaves an invoice written by hand
        case AsyncError():
          setState(() => _waiting = false);
        case _:
          break;
      }
    }, fireImmediately: true);
  }

  /// Writes in the engagement's customer and its line; the price is the person's.
  void _from(ServiceFulfilment e) {
    _waiting = false;
    _engagement = e;
    _doc
      ..subject = e.subjectId
      ..replaceLines([
        StandaloneLine(
          description: e.scope.description,
          quantity: e.scope.quantity,
          unitCode: e.scope.unit,
          unitLabel: e.scope.unit.isEmpty ? '' : lineUnitName(context.l10n, code: e.scope.unit),
          unitPrice: '',
        ),
      ], locale: appFormatOf(context).locale);
    _billing = _doc.lines.first;
    _rentals.start(null);
  }

  @override
  void dispose() {
    _pricing?.close();
    _doc.dispose();
    super.dispose();
  }

  /// Takes an edit: the prices are asked again when the customer or the service date changed, and the checked invoice
  /// is dropped.
  void _edited() {
    // a saved draft keeps the lines it was saved with: nothing is offered there
    if (widget.projectDraft == null) _rentals.customerSeen();
    _prices.documentChanged(_doc.lines);
    _attempt.edited();
  }

  /// Makes the new invoice out to [customer] as a choice by hand does.
  void _startFor(String customer) {
    _doc..customerChosen(customer)..subject = customer;
    _edited();
  }

  /// Shows a price that arrived. It makes a checked invoice stale as an edit does, but never touches a request under
  /// way: one that is being issued, or whose answer did not come, keeps its identity.
  void _priceArrived() {
    if (!mounted) return;
    if (_attempt.busy || _attempt.isUnknown) {
      setState(() => _priceMoved = true);
    } else {
      _attempt.edited();
    }
  }

  /// The due date proposed until a person sets one: after the payment terms in force -- the profile the invoice names
  /// (#4712), else the customer's own, else the business's default (#4862) -- else the registered default term.
  DateTime _due(DateTime today) => _doc.endOn(
        today,
        (start) => offeredDueOn(start, ref.read(invoiceTermsInForceProvider(_terms)), days: ref.read(invoiceDueDaysProvider)),
      );

  /// The payment terms the invoice falls due under: the profile it names and its customer.
  InvoiceTermsKey get _terms =>
      (workspaceId: ref.read(invoicingBusinessProvider).id, profileId: _doc.termsProfileId, memberId: _doc.subject);

  StandaloneDraft? _draft(DateTime today, StandaloneSaved? saved) {
    final customer = _doc.subject;
    if (customer == null) return null;
    return StandaloneDraft(
      draftId: saved?.draftId,
      revision: saved?.revision,
      subjectMemberId: customer,
      serviceDate: _doc.startOn(today),
      dueOn: _due(today),
      buyerReference: _doc.referenceText,
      purchaseOrder: _doc.orderText,
      lines: _doc.toLines(context),
      terms: ref.read(paymentTermProfilesOnProvider) ? DocumentTerms(_doc.termsProfileId) : null,
    );
  }

  Future<void> _check(String workspaceId) async {
    final draft = _draft(ref.read(businessDayProvider), _attempt.basis ?? _projectBasis);
    if (draft == null) return;
    _priceMoved = false;
    await _attempt.check(() => ref.read(standaloneIssuanceProvider).check(workspaceId: workspaceId, draft: draft, first: _firstSave));
    if (!mounted) return;
    setState(() => _doc.takeMissing(_attempt.missing, const []));
    // the identities the server kept for the lines, so the next save keeps them
    if (widget.projectDraft != null) _projectBasis = _attempt.basis ?? _projectBasis;
    _doc.takeLineIds(_attempt.basis?.lines ?? const <StandaloneLine>[]);
    if (_priceMoved) _attempt.edited();
  }

  /// Checks the invoice again after something it lacks was given elsewhere, unless a request is under way.
  void _checkAgain(String workspaceId) {
    if (mounted && !_attempt.busy && !_attempt.isUnknown) unawaited(_check(workspaceId));
  }

  Future<void> _issue(String workspaceId) async {
    final saved = _attempt.basis;
    if (saved == null || !(_attempt.document?.ready ?? false)) return;
    // One identity per confirmed revision: a second tap is the same attempt.
    StandaloneIssueAttempt attemptOf(String requestId) => StandaloneIssueAttempt(
      workspaceId: workspaceId,
      draftId: saved.draftId,
      revision: saved.revision,
      requestId: requestId,
    );
    if (_doc.subject case final id?) {
      _sendOn = (memberId: id, run: LinkedDeliveryRun(ref, context, _straight, workspaceId, customer: id, document: saved.draftId));
    }
    final issuance = ref.read(standaloneIssuanceProvider);
    final outcome = await _attempt.issue(
      send: (requestId) => issuance.issue(attemptOf(requestId)),
      look: (requestId, unknown) => issuance.look(attemptOf(requestId), unknown),
    );
    await _arrive(outcome);
  }

  /// Whether the invoice goes straight to a linked customer, and the delivery of the last press of Issue.
  late final _straight = LinkedDeliveryChoice.of(ref, _projectBasis?.draftId);
  ({String memberId, LinkedDeliveryRun run})? _sendOn;

  Future<void> _look() async => _arrive(await _attempt.lookAgain());

  /// Where a settled answer leads: the invoice, or a word that a validation policy holds it.
  Future<void> _arrive(CommandOutcome<StandaloneIssued>? outcome) async {
    if (!mounted || outcome == null) return;
    switch (outcome) {
      case CommandDone(:final value):
        if (_sendOn case final on?) unawaited(on.run.deliver({on.memberId: value.invoiceId}));
        // The page that opens next looks the invoice up in this list, which the menu's count keeps from before.
        ref
          ..invalidate(invoicesProvider)
          ..invalidate(rentalsToInvoiceProvider);
        final e = _engagement;
        final lineId = _doc.lines.contains(_billing) ? _billing?.lineId : null;
        if (e == null || lineId == null) {
          context.go('$invoicesPath/${value.invoiceId}');
        } else {
          await _link(e, value, lineId);
        }
      case CommandHeld():
        // A validation policy holds the invoice: nothing is issued yet.
        AppSnack.info(context, context.l10n.validationSentForApproval);
      case CommandRefused() || CommandUnreached():
        break;
    }
  }

  /// #4636 -- the issued line bills the engagement: the engagement opens with it; a link not made is said, and the
  /// engagement still offers it.
  Future<void> _link(ServiceFulfilment e, StandaloneIssued issued, String lineId) async {
    final l = context.l10n;
    final workspaceId = ref.read(invoicingBusinessProvider).id;
    final outcome = await ref
        .read(serviceFulfilmentCommandProvider)
        .linkInvoice(workspaceId, e.id, invoiceId: issued.invoiceId, lineId: lineId);
    if (!mounted) return;
    ref
      ..invalidate(serviceFulfilmentProvider((workspaceId: workspaceId, fulfilmentId: e.id)))
      ..invalidate(serviceFulfilmentsProvider(workspaceId));
    if (outcome is CommandDone) {
      AppSnack.success(context, l.engagementSaidLinked);
      context.go(Routes.moneyEngagement(e.id));
    } else {
      AppSnack.info(context, l.engagementLinkLater);
      context.go('$invoicesPath/${issued.invoiceId}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final on = featureOn(ref.watch(enabledFeatureKeysProvider), 'standaloneInvoicing', byDefault: false);
    if (!on) {
      return Scaffold(
        appBar: standaloneInvoiceBar(context),
        body: Center(
          child: Padding(padding: AppSpacing.xlAll, child: Text(l.standaloneInvoiceUnavailable, textAlign: TextAlign.center)),
        ),
      );
    }
    final workspaceId = ref.watch(invoicingBusinessProvider.select((b) => b.id));
    final locked = _attempt.busy || _attempt.isUnknown;
    return Scaffold(
      appBar: standaloneInvoiceBar(context),
      body: ListView(
        padding: AppSpacing.lgAll,
        children: [
          if (_waiting || _rentals.opening)
            const LoadingView()
          else if (_rentals.failure case final error?)
            RentalsUnread(error: error, onRetry: () => unawaited(_rentals.open()))
          else ...[
            StartCustomer(
              workspaceId: workspaceId,
              customerId: widget.rentals == null && widget.engagementId == null ? widget.customerId : null,
              isFree: () => _doc.subject == null && !locked,
              // recorder-key-exempt: draws nothing
              onChoose: _startFor,
            ),
            _composer(context, workspaceId, locked),
          ],
          ..._status(context, workspaceId),
          const FormGap(),
          StandaloneInvoiceActions(
            onCheck: locked || _doc.subject == null ? null : () => _check(workspaceId),
            onIssue: locked || !(_attempt.document?.ready ?? false) ? null : () => _issue(workspaceId),
          ),
        ],
      ),
    );
  }

  Widget _composer(BuildContext context, String workspaceId, bool locked) {
    final l = context.l10n;
    final today = ref.watch(businessDayProvider);
    // the due date offered follows the payment terms when they are read
    ref
      ..watch(invoiceDueDaysProvider)
      ..watch(invoiceTermsInForceProvider(_terms));
    return DocumentComposer(
      key: const ValueKey('standalone-composer'),
      workspaceId: workspaceId,
      draft: _doc,
      words: DocumentComposerWords(
        keyPrefix: 'standalone',
        customerHint: l.standaloneInvoiceCustomerChoose,
        startLabel: l.standaloneInvoiceServiceDate,
        startKey: 'standalone-service-date',
        endLabel: l.standaloneInvoiceDueDate,
        endKey: 'standalone-due-date',
        referenceLabel: l.standaloneInvoiceBuyerReference,
        orderLabel: l.standaloneInvoiceOrderNumber,
      ),
      startShown: _doc.startOn(today),
      endShown: _due(today),
      locked: locked,
      pieces: true,
      onChanged: _edited,
      onReferenceChanged: _attempt.edited,
      pricing: _prices,
      linesLead: RentalOffer(rentals: _rentals, workspaceId: workspaceId, customer: _doc.subject, enabled: !locked),
      priceFacts: (line) =>
          _prices.facts(l, line, key: 'standalone-line-${_doc.lines.indexOf(line)}-price-source'),
    );
  }

  /// What stands in the way: an answer that did not come, a rental another invoice bills, a server too slow, or what is
  /// missing. Null when nothing does.
  Widget? _trouble(BuildContext context, String workspaceId) {
    final l = context.l10n;
    // Once the business's facts are entered, the same draft is checked again.
    final way = sellerFactsWayOf(context, ref, _attempt.missing, onFilled: () {
      if (mounted) unawaited(_check(workspaceId));
    });
    if (_attempt.isUnknown) {
      return InlineBanner(
        key: const ValueKey('standalone-unknown'),
        icon: Icons.help_outline,
        text: l.standaloneInvoiceUnknown,
        actionLabel: l.standaloneInvoiceLookAgain,
        onAction: _attempt.busy ? null : _look,
      );
    }
    if (_attempt.refusal case final refusal?) {
      if (rentalInvoicedRefusalOf(refusal) case final billed?) {
        return RentalInvoicedBanner(billed);
      }
    }
    if (_attempt.stopped) return InlineBanner(key: const ValueKey('standalone-stopped'), icon: Icons.error_outline, text: l.failureServerTooSlow);
    if (!_attempt.refused && !_attempt.checkUnreached) return null;
    return InlineBanner(
      key: const ValueKey('standalone-missing'),
      icon: Icons.error_outline,
      text: [
        if (_attempt.checkUnreached && _projectBasis == null) l.requestUnanswered // the next check finds the draft
        else if (_attempt.missing.isEmpty) l.standaloneInvoiceRefused else standaloneMissingSentence(l, _attempt.missing),
        ?way.note,
      ].join('\n'),
      actionLabel: way.label ?? (_doc.firstAsk == null ? null : l.draftShowMissing),
      onAction: way.open ?? (_doc.firstAsk == null ? null : _doc.leadToMissing),
    );
  }

  /// The banner about the attempt, if there is something to say, and the checked invoice.
  List<Widget> _status(BuildContext context, String workspaceId) {
    final preview = _attempt.document;
    return [
      const FormGap(),
      ?_trouble(context, workspaceId),
      if (_doc.subject case final subject? when _doc.lines.any((line) => line.goodsUnit != null))
        FreeInvoiceGoodsNotice(
          workspaceId: workspaceId,
          subjectId: subject,
          // recorder-key-exempt: the notice's own buttons carry their keys
          onAnswered: () => _checkAgain(workspaceId),
        ),
      if (preview != null && preview.ready)
        PreviewedDocumentCard(
          key: const ValueKey('standalone-preview'),
          preview: preview,
          buyer: switch (_doc.subject) {
            final subject? => DocumentBuyer(
              keyPrefix: 'standalone-preview',
              workspaceId: workspaceId,
              subjectId: subject,
              locked: _attempt.busy || _attempt.isUnknown,
              // a buyer changed after the check is checked again before it is issued
              // recorder-key-exempt: its own controls carry the keys of the prefix
              onChanged: _attempt.edited,
            ),
            null => null,
          },
        ),
      if (preview != null && preview.ready)
        LinkedDeliveryLine(workspaceId: workspaceId, memberId: _doc.subject, choice: _straight, enabled: !_attempt.busy && !_attempt.isUnknown),
    ];
  }
}
