// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the order editor (`/money/orders/:id/edit`, `new` for a new
// order): the customer, the day it was ordered and the day it is wanted by, the
// customer's reference, the notes and the lines of the working draft revision,
// saved at the version it was read. The lines are the composer's own (#4165):
// the server reads quantities and prices exactly and works the amounts out when
// the order is confirmed, so the editor shows none. Save draft and Confirm stand
// in the bottom bar with what the last one answered above them; a stale save,
// an incomplete order and a lost answer are each said, never swallowed.
// #4795 -- a long task (LongTaskPage), as the quote's editor: the form in its
// column and, at the desk, what the lines come to beside it; on a phone that
// summary follows the fields.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import '../../domain/customer_order.dart';
import '../../domain/line_numbering.dart';
import '../../domain/order_project_choice.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/line_price_provider.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart' show paymentTermProfilesOnProvider;
import '../orders/order_dates_parts.dart';
import '../orders/order_editor_form.dart';
import '../orders/order_header_fields.dart';
import '../orders/order_kind_fields.dart';
import '../orders/order_line_fields.dart';
import '../orders/order_one_time_customer.dart';
import '../orders/order_text.dart';
import '../quotes/draft_lines_summary.dart';
import '../standalone/document_buyer.dart';
import '../standalone/document_composer.dart';
import '../standalone/document_lines_room.dart';
import '../standalone/line_asks.dart';
import '../standalone/line_facts.dart';
import '../standalone/line_pricing.dart';
import '../standalone/line_wanted_field.dart';
import '../standalone/numbered_lines.dart';
import '../standalone/standalone_line_form.dart' show StandaloneLineForm;
import '../standalone/start_customer.dart';
import 'money_view_data.dart';

class CustomerOrderEditorScreen extends ConsumerStatefulWidget {
  const CustomerOrderEditorScreen({super.key, required this.orderId, this.showMissing = false, this.customerId});

  /// The order being edited, or `new`.
  final String orderId;

  /// Whether the editor opens at the first part the draft still lacks.
  final bool showMissing;

  /// Whom a new order starts for; null for nobody. An order already made is never changed by it.
  final String? customerId;

  @override
  ConsumerState<CustomerOrderEditorScreen> createState() => _EditorState();
}


class _EditorState extends ConsumerState<CustomerOrderEditorScreen> {
  late final OrderEditorForm _form = OrderEditorForm(_isNew ? null : widget.orderId);

  bool get _isNew => widget.orderId == newOrderId;

  /// The configured prices of the lines, asked for the order's customer, date, currency and discount.
  LinePricing? _pricing;

  /// What the last save changed in the prices shown, or that they could not be read back; null when nothing did.
  String? _pricesSaid;

  /// The configured prices of the lines of [workspaceId]'s order, made once the draft is in the form.
  LinePricing _pricesOf(String workspaceId) => _pricing ??= LinePricing(
    read: (question) => ref.read(draftLinePriceReaderProvider).linePrice(workspaceId, question),
    document: () => (
      memberId: _form.doc.subject,
      onDate: _form.doc.startDate,
      currency: _form.header.currency,
      discount: _form.header.discountPercent,
    ),
    format: () => appFormatOf(context),
    currency: ref.read(invoicingBusinessProvider).currency,
    changed: _form.changed,
  );

  /// Tells the screen of an edit; the configured prices are asked again when the document they depend on changed.
  void _edited(String workspaceId) {
    _pricesOf(workspaceId).documentChanged(_form.doc.lines);
    _form.changed();
  }

  @override
  void dispose() {
    _pricing?.close();
    _form.dispose();
    super.dispose();
  }

  /// Makes the new order out to [customerId] as a choice by hand does.
  void _startFor(String workspaceId, String customerId) {
    _form.doc.subject = customerId;
    _edited(workspaceId);
  }

  void _say(String? words, {bool busy = false}) => _form
    ..busy = busy
    ..said = words
    ..changed();

  /// Saves the draft; true when the server kept it. Its line identities are read back so the next save keeps them.
  Future<bool> _save(String workspaceId) async {
    // #4996 -- a refused line number is said under its field; nothing is sent while one stands
    if (_form.doc.hasNumberProblem) {
      _form.said = context.l10n.lineNumberFix;
      return false;
    }
    _form.doc.sortByNumber();
    final input = _form.input(context, namesTerms: ref.read(paymentTermProfilesOnProvider));
    if (input == null) {
      // the one-time customer's problems stand under its fields; the first is said beside the actions too
      _form.said = _form.oneTime.errors.values.firstOrNull;
      return false;
    }
    final commands = ref.read(customerOrderCommandProvider);
    final outcome = await commands.saveDraft(
      workspaceId,
      input: input,
      orderId: _form.orderId,
      expectedVersion: _form.version,
    );
    if (!mounted) return false;
    final l10n = context.l10n;
    switch (outcome) {
      case CommandDone(:final value):
        _form
          ..orderId = value.orderId
          ..version = value.version
          ..revision = value.revision
          ..proposal.saved();
        // the server sets the currency on every save (a draft never confirmed takes the business's): the field shows
        // the one it kept, and the next save sends it back
        if (value.currency case final code?) _form.header = _form.header.withCurrency(code);
        final read = await commands.read(workspaceId, value.orderId);
        if (!mounted) return false;
        final saved = read?.draft?.lines;
        _form.doc
          ..takeLineIds(saved ?? const <StandaloneLine>[])
          ..takeMissing(read?.draft?.missing ?? value.missing, saved ?? const <StandaloneLine>[]);
        // the server chose the configured prices: they are shown, and said when they are not the ones shown before
        _pricesSaid = _pricesOf(workspaceId).afterSave(l10n, _form.doc.lines, saved);
        if (read?.draft case final draft?) {
          acceptPrices(_form.doc.lines, draft.acceptedLines, discount: draft.header.discountPercent);
        }
        // a removed line took its link with it; the others keep theirs
        _form.origins = read?.draft?.lineOrigins ?? _form.origins;
        _form.dates = read?.draft?.lineDates ?? _form.dates;
        // a one-time customer is the order's from its first save: later saves name it
        _form.doc.subject ??= read?.subjectId;
        if (input.oneTimeParty != null) ref.invalidate(billingCustomersProvider(workspaceId));
        // the page's close now leads to the order it made
        if (mounted) setState(() {});
        ref.invalidate(customerOrdersProvider(workspaceId));
        return true;
      case CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)):
        _say(_form.doc.refusalText(l10n, refusal.missing, () => orderRefusalText(l10n, refusal, format: appFormatOf(context))), busy: true);
      case _:
        _say(l10n.orderUnreached, busy: true);
    }
    return false;
  }

  Future<void> _saveDraft(String workspaceId) async {
    _say(null, busy: true);
    final ok = await _save(workspaceId);
    if (!mounted) return;
    final l10n = context.l10n;
    final asked = _form.doc.askSaid(l10n, l10n.draftSavedMissing);
    _say(ok ? [?_pricesSaid, asked ?? (_pricesSaid == null ? l10n.quoteDraftSaved : '')].join(' ').trim() : _form.said);
  }

  Future<void> _confirm(String workspaceId) async {
    _say(null, busy: true);
    final ok = await _save(workspaceId);
    final id = _form.orderId;
    final revision = _form.revision;
    final version = _form.version;
    if (!ok || id == null || revision == null || version == null) {
      if (mounted) _say(_form.said);
      return;
    }
    if (!mounted) return;
    // an order is never confirmed with a part missing, nor at prices nobody saw: the person looks at them first
    if (_form.doc.askSaid(context.l10n, context.l10n.orderNotConfirmedMissing) ?? _pricesSaid case final said?) {
      _say(said);
      return;
    }
    final outcome = await ref
        .read(customerOrderCommandProvider)
        .confirm(workspaceId, id, revision: revision, version: version);
    if (!mounted) return;
    final l10n = context.l10n;
    unawaited(savedTo(ref, const ['customer_orders']));
    switch (outcome) {
      case CommandDone():
        context.go(Routes.moneyOrder(id));
      case CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)):
        _say(orderRefusalText(l10n, refusal, format: appFormatOf(context)));
      case _:
        _say(l10n.orderUnreached);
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
        : ref.watch(customerOrderProvider((workspaceId: id, orderId: widget.orderId)));
    // The working draft is taken before the page under it is built, so the
    // bar's actions and the fields say the same order from the first frame.
    // #4414 kept: a guard on the draft taken, the failure is drawn below
    if (read != null && read.hasValue && !read.hasError) {
      _form.load(read.requireValue);
      if (widget.showMissing) _form.doc.leadToMissingOnceBuilt();
    }
    final Widget body;
    if (id == null) {
      body = const SizedBox.shrink();
    } else if (read != null && !_form.loaded) {
      body = AsyncReadBody(
        value: read,
        refusal: (e) => e is OrderRefusal ? orderRefusalText(l10n, e) : null,
        onRetry: () => ref.invalidate(customerOrderProvider((workspaceId: id, orderId: widget.orderId))),
        data: (order) => _body(context, id, order),
      );
    } else {
      body = _body(context, id, null);
    }
    // #4795 -- a long task: the form in its column, what the lines come to beside it at the desk
    return ListenableBuilder(
      listenable: _form,
      builder: (context, _) => LongTaskPage(
        wideForm: true,
        // what the lines come to stands beside them only where each keeps its one row
        formMinWidth: documentFormMinWidth(context, ref, _form.doc, ofDocument: _form.doc.endDate),
        title: _isNew ? l10n.ordersNew : l10n.orderEditTitle,
        closeKey: const ValueKey('order-editor-close'),
        fallbackAddress: switch (_form.orderId) {
          final orderId? => Routes.moneyOrder(orderId),
          null => Routes.moneyOrders,
        },
        summary: _summary(),
        form: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (id != null && _isNew)
              StartCustomer(
                workspaceId: id,
                customerId: widget.customerId,
                isFree: () => _form.doc.subject == null && !_form.oneTime.on,
                // recorder-key-exempt: draws nothing
                onChoose: (customer) => _startFor(id, customer),
              ),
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
    keyPrefix: 'order',
    note: context.l10n.orderAmountsOnConfirm,
    noteKey: const ValueKey('order-amounts-on-confirm'),
  );

  /// Save draft and Confirm, the main one last, under what the last action
  /// answered. Neither is offered before the order has a customer.
  Widget _actions(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    final off = _form.busy || (_form.doc.subject == null && !_form.oneTime.on);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_form.said case final said?)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.sm),
            child: Text(said, key: const ValueKey('order-said')),
          ),
        if (_form.said != null) LeadToMissing(draft: _form.doc, keyPrefix: 'order'),
        BottomActionBar(
          actions: [
            OutlinedButton(
              key: const ValueKey('order-save-draft'),
              onPressed: off ? null : () => unawaited(_saveDraft(workspaceId)),
              child: Text(l10n.quoteSaveDraft, textAlign: TextAlign.center),
            ),
            FilledButton(
              key: const ValueKey('order-confirm-now'),
              onPressed: off ? null : () => unawaited(_confirm(workspaceId)),
              child: Text(l10n.orderConfirm, textAlign: TextAlign.center),
            ),
          ],
        ),
      ],
    );
  }

  Widget _body(BuildContext context, String workspaceId, CustomerOrder? order) {
    if (order != null && !_form.loaded) _form.load(order);
    return ListenableBuilder(listenable: _form, builder: (context, _) => _fields(context, workspaceId));
  }

  /// The projects the order may be for, null while the project book is not available; the one running for the customer is
  /// proposed on the way, as soon as both are known. A failed read proposes none.
  AsyncValue<List<OrderProjectChoice>>? _proposeProject(String workspaceId, DateTime today) {
    final projects = MoneyViewData.gates(ref).projectBookOn ? ref.watch(orderProjectChoicesProvider(workspaceId)) : null;
    _form.header = _form.proposal.on(
      _form.header,
      customer: _form.oneTime.on ? null : _form.doc.subject,
      // #4414 kept: what a failed read leaves to propose; the project field shows the failure
      projects: projects == null || projects.hasError ? null : projects.value,
      day: today,
    );
    return projects;
  }

  /// The order's kind and what it names, for the first card. What the person chooses there ends the proposing.
  ({Widget type, Widget? names}) _kind(
    String workspaceId,
    OrderHeaderScope scope,
    AsyncValue<List<OrderProjectChoice>>? projects, {
    required bool offersOneTime,
  }) => orderKindFields(
    header: _form.header,
    scope: scope,
    projects: (
      read: projects,
      readAgain: () => ref.read(orderProjectsReadAgainProvider)(workspaceId),
      proposedId: _form.proposal.projectId,
      savedTitle: _form.savedProjectTitle,
    ),
    // recorder-key-exempt: hands the callback on to the keyed fields
    onChanged: _form.busy
        ? null
        : (header) {
            // a retail sale opens on the one-time customer's form, while nobody chose otherwise
            final oneTime = _form.oneTime;
            if (offersOneTime && header.type == OrderType.retail && !oneTime.touched && _form.doc.subject == null) {
              oneTime.on = true;
            }
            _form
              ..proposal.decided()
              ..header = header;
            _edited(workspaceId);
          },
  );

  Widget _fields(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    // the one-time customers are read too, so the order's own opens on its form; the customer field says a failed read
    final read = documentParties(ref, workspaceId);
    final customers = read.hasValue ? read.requireValue : const <BillingParty>[];
    final today = ref.watch(businessDayProvider);
    final doc = _form.doc;
    final oneTime = _form.oneTime..filming = ref.watch(recordingPrivacyProvider);
    final own = customers.where((c) => c.subjectId == doc.subject).firstOrNull;
    // a draft of a one-time customer never confirmed opens on its form, as it was entered
    if (own != null && own.oneTime && !_form.typeFixed) oneTime.takeFrom(own);
    // the switch is offered while the order has no customer of the list: before its first save, or for its own
    // one-time customer until the first confirmation
    final offersOneTime = MoneyViewData.gates(ref).oneTimeCustomersOn && !_form.typeFixed &&
        (_form.orderId == null || (own?.oneTime ?? false));
    final projects = _proposeProject(workspaceId, today);
    final scope = (workspaceId: workspaceId, subjectId: doc.subject, orderId: _form.orderId, typeFixed: _form.typeFixed);
    // The long task's column holds the form; at the desk the summary stands beside it, below that after the fields.
    // built whole, so a message can lead to a line that is out of view
    return SingleChildScrollView(
      padding: AppSpacing.mdAll,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DocumentComposer(
          key: const ValueKey('order-composer'),
          workspaceId: workspaceId, findsCustomerCodes: true,
          draft: doc,
          words: DocumentComposerWords(
            keyPrefix: 'order',
            customerHint: l10n.quoteChooseCustomer,
            startLabel: l10n.orderFieldOrderedOn,
            startKey: 'order-ordered-on',
            endLabel: l10n.orderFieldRequestedOn,
            endKey: 'order-wanted-by',
            referenceLabel: l10n.quoteFieldReference,
            notesLabel: l10n.quoteFieldNotes,
            noCustomers: l10n.orderNoCustomers,
          ),
          kind: _kind(workspaceId, scope, projects, offersOneTime: offersOneTime),
          customerLead: offersOneTime && _form.orderId == null
              ? OrderOneTimeCustomerSwitch(
                  key: const ValueKey('order-one-time-customer'),
                  value: oneTime.on,
                  onChanged: _form.busy
                      ? null
                      : (on) => _form
                          ..oneTime.on = on
                          ..oneTime.touched = true
                          ..changed(),
                )
              : null,
          customerOverride: offersOneTime && oneTime.on && oneTime.ready
              ? OrderOneTimeCustomerFields(
                  key: const ValueKey('order-one-time-form'),
                  state: oneTime,
                  locked: _form.busy,
                  onChanged: _form.changed,
                )
              : null,
          startShown: doc.startOn(today),
          endShown: doc.endDate,
          locked: _form.busy,
          onChanged: () => _edited(workspaceId),
          charges: (own: _form.header.policies.deliveryCharges),
          pricing: _pricesOf(workspaceId),
          lineFacts: (line) => _lineFacts(l10n, line),
          // the day each line is wanted by, locked while the order's own day is set
          lineDay: (
            ofDocument: doc.endDate,
            field: (i, line) => LineWantedField(
              key: ValueKey('order-line-$i-wanted-by'),
              line: line,
              fieldKey: 'order-line-$i-wanted-by-field',
              documentDay: doc.endDate,
              lockedReason: l10n.orderLineDateSetByOrder,
              locked: _form.busy,
              onChanged: _form.changed,
            ),
          ),
          // where the goods of a line go, and whether a part of them may be delivered
          lineFields: (i, line) => line.itemId == null ? null : OrderLineFields(
            key: ValueKey('order-line-$i-fields'),
            index: i,
            line: line,
            workspaceId: workspaceId,
            order: (subjectId: doc.subject, header: _form.header),
            locked: _form.busy,
            onChanged: _form.changed,
          ),
        ),
        // the fields of the header store, drawn from one list: a new header field is an entry there, not a layout
        OrderHeaderFields(
          key: const ValueKey('order-header-fields'),
          header: _form.header,
          locked: _form.busy,
          scope: scope,
          onChanged: (header) {
            _form.header = header;
            _edited(workspaceId);
          },
        ),
        if (!(LongTaskLayout.maybeOf(context)?.summaryBeside ?? false)) _summary(),
      ]),
    );
  }

  /// What the editor knows of [line]: the quote line it came from, matched by the line's identity, so a line keeps
  /// naming it however it is renumbered or moved, and the day the seller promised to ship it (its day wanted is in
  /// its field), and where its price comes from.
  List<LineFact> _lineFacts(AppLocalizations l10n, StandaloneLineForm line) {
    final key = 'order-line-${_form.doc.lines.indexOf(line)}';
    return [
      if (_form.origins[line.lineId] case final origin?) orderLineOriginFact(l10n, origin, key: '$key-from-quote'),
      ...orderLineDateFacts(context, _form.dates[line.lineId], keyPrefix: key, wanted: false),
      ...?_pricing?.facts(l10n, line, key: '$key-price-source'),
    ];
  }
}
