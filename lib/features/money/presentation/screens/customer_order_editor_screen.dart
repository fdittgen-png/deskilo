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
import '../../../../core/settings/active_settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_customer.dart';
import '../../domain/customer_order.dart';
import '../../domain/line_numbering.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/line_price_provider.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart' show paymentTermProfilesOnProvider;
import '../orders/order_dates_parts.dart';
import '../orders/order_header_fields.dart';
import '../orders/order_one_time_customer.dart';
import '../orders/order_text.dart';
import '../quotes/draft_lines_summary.dart';
import '../standalone/document_composer.dart';
import '../standalone/line_facts.dart';
import '../standalone/line_pricing.dart';
import '../standalone/line_wanted_field.dart';
import '../standalone/numbered_lines.dart';
import '../standalone/standalone_line_form.dart' show StandaloneLineForm;
import 'money_view_data.dart';

class CustomerOrderEditorScreen extends ConsumerStatefulWidget {
  const CustomerOrderEditorScreen({super.key, required this.orderId});

  /// The order being edited, or `new`.
  final String orderId;

  @override
  ConsumerState<CustomerOrderEditorScreen> createState() => _EditorState();
}

/// What the editor holds: the fields of the working draft, the order and draft
/// version it edits (null until the first save of a new order) and where the
/// save stands. A change tells its listeners; the screen rebuilds from it.
class _OrderForm extends ChangeNotifier {
  _OrderForm(this.orderId);

  final doc = CommercialDocumentDraft();
  String? orderId;
  int? version;
  int? revision;

  /// The draft's header store, as read and as its fields changed it; saved whole, so no key it held is lost. It
  /// carries the order's kind too, which the server keeps on the order.
  CustomerOrderHeader header = const CustomerOrderHeader();

  /// Whether the order's kind is fixed: it is once the order was confirmed.
  bool typeFixed = false;

  /// A customer met once, entered on the order in place of one chosen from the list.
  final oneTime = OrderOneTimeCustomer();

  /// The quote line each line came from, by the line's identity, as the server last answered; the server keeps them
  /// on every save, so the editor only shows them.
  Map<String, OrderLineOrigin> origins = const {};

  /// The days of each line by its identity, as the server last answered: the editor shows the ship day beside the line.
  Map<String, OrderLineDates> dates = const {};
  bool loaded = false;
  bool busy = false;
  String? said;

  void changed() => notifyListeners();

  /// Takes the working draft of [order] into the form (once), without telling anyone: it runs while the screen builds.
  void load(CustomerOrder order) {
    loaded = true;
    final draft = order.draft;
    if (draft == null) return;
    doc
      ..subject = order.subjectId
      ..startDate = draft.orderedOn
      ..endDate = draft.requestedOn
      ..termsProfileId = draft.paymentTermProfileId;
    header = order.draftHeader;
    typeFixed = order.typeFixed;
    doc.reference.text = draft.buyerReference;
    doc.notes.text = draft.notes;
    version = draft.draftVersion;
    revision = draft.revision;
    origins = draft.lineOrigins;
    dates = draft.lineDates;
    doc.replaceLines(draft.lines);
    acceptPrices(doc.lines, draft.acceptedLines, discount: header.discountPercent);
    // #4996 -- the lines read in the order of their numbers; a line without one is numbered
    if (doc.numberStep case final step?) doc.startNumbering(step);
  }

  /// The draft as the server takes it, or null before a customer is chosen or while the one-time customer entered
  /// breaks a rule of the customer form (its problems are then shown under its fields); [namesTerms] while the
  /// business keeps payment-term profiles (#4712).
  OrderDraftInput? input(BuildContext context, {required bool namesTerms}) {
    final subject = doc.subject;
    final party = oneTime.on ? oneTime.check(context.l10n) : null;
    if (oneTime.on && party == null) return null;
    if (subject == null && party == null) return null;
    // the order's day replaces its lines' days, as the server stores them: cleared later, the lines keep it
    doc.giveLinesDay(doc.endDate);
    return OrderDraftInput(
      subjectId: subject,
      oneTimeParty: party,
      // only the save that makes the customer needs its request: later ones name the order
      requestId: party != null && orderId == null ? oneTime.requestIdFor(party) : null,
      orderedOn: doc.startDate,
      requestedOn: doc.endDate,
      buyerReference: doc.referenceText,
      notes: doc.notesText,
      lines: doc.toLines(context),
      terms: namesTerms ? DocumentTerms(doc.termsProfileId) : null,
      header: header,
    );
  }

  @override
  void dispose() {
    doc.dispose();
    oneTime.dispose();
    super.dispose();
  }
}

class _EditorState extends ConsumerState<CustomerOrderEditorScreen> {
  late final _OrderForm _form = _OrderForm(_isNew ? null : widget.orderId);

  bool get _isNew => widget.orderId == newOrderId;

  /// The configured prices of the lines, asked for the order's customer, date, currency and discount.
  LinePricing? _pricing;

  /// What the last save changed in the prices shown, or that they could not be read back; null when nothing did.
  String? _pricesSaid;

  /// The configured prices of the lines of [workspaceId]'s order, made once the draft is in the form.
  LinePricing _pricesOf(String workspaceId) => _pricing ??= LinePricing(
    read: (question) => ref.read(linePriceReaderProvider).linePrice(workspaceId, question),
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
          ..revision = value.revision;
        // the server sets the currency on every save (a draft never confirmed takes the business's): the field shows
        // the one it kept, and the next save sends it back
        if (value.currency case final code?) _form.header = _form.header.withCurrency(code);
        final read = await commands.read(workspaceId, value.orderId);
        if (!mounted) return false;
        final saved = read?.draft?.lines;
        _form.doc.takeLineIds(saved ?? const <StandaloneLine>[]);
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
        _say(orderRefusalText(l10n, refusal, format: appFormatOf(context)), busy: true);
      case _:
        _say(l10n.orderUnreached, busy: true);
    }
    return false;
  }

  Future<void> _saveDraft(String workspaceId) async {
    _say(null, busy: true);
    final ok = await _save(workspaceId);
    if (!mounted) return;
    _say(ok ? _pricesSaid ?? context.l10n.quoteDraftSaved : _form.said);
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
    // an order is never confirmed at prices nobody saw: the person looks at them first
    if (_pricesSaid case final said?) {
      if (mounted) _say(said);
      return;
    }
    final outcome = await ref
        .read(customerOrderCommandProvider)
        .confirm(workspaceId, id, revision: revision, version: version);
    if (!mounted) return;
    final l10n = context.l10n;
    ref
      ..invalidate(customerOrdersProvider(workspaceId))
      ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: id)));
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
    if (read != null && read.hasValue && !read.hasError) _form.load(read.requireValue);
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
    return LongTaskPage(
      wideForm: true,
      title: _isNew ? l10n.ordersNew : l10n.orderEditTitle,
      closeKey: const ValueKey('order-editor-close'),
      fallbackAddress: switch (_form.orderId) {
        final orderId? => Routes.moneyOrder(orderId),
        null => Routes.moneyOrders,
      },
      summary: ListenableBuilder(listenable: _form, builder: (context, _) => _summary()),
      form: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: body),
          if (id != null) ListenableBuilder(listenable: _form, builder: (context, _) => _actions(context, id)),
        ],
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

  Widget _fields(BuildContext context, String workspaceId) {
    final l10n = context.l10n;
    // empty-ok: no customer list means nothing to choose and the form says so; the one-time customers are read too, so
    // the order's own is named, but none is offered
    final customers = ref.watch(billingCustomersWithOneTimeProvider(workspaceId)).value ?? const <BillingParty>[]; // empty-ok: no customer list means nothing to choose
    final today = ref.watch(businessDayProvider);
    final doc = _form.doc;
    final oneTime = _form.oneTime;
    final own = customers.where((c) => c.subjectId == doc.subject).firstOrNull;
    // a draft of a one-time customer never confirmed opens on its form, as it was entered
    if (own != null && own.oneTime && !_form.typeFixed) oneTime.takeFrom(own);
    // the switch is offered while the order has no customer of the list: before its first save, or for its own
    // one-time customer until the first confirmation
    final offersOneTime = MoneyViewData.gates(ref).oneTimeCustomersOn && !_form.typeFixed &&
        (_form.orderId == null || (own?.oneTime ?? false));
    // The long task's column holds the form; at the desk the summary stands beside it, below that after the fields.
    return ListView(
      padding: AppSpacing.mdAll,
      children: [
        DocumentComposer(
          key: const ValueKey('order-composer'),
          workspaceId: workspaceId,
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
          // #4642 -- an archived customer is offered for nothing new, nor is a one-time one; the order's own stays named
          customers: [
            for (final c in customers)
              if ((!c.archived && !c.oneTime) || c.subjectId == doc.subject) (id: c.subjectId, name: c.displayName),
          ],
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
          customerOverride: offersOneTime && oneTime.on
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
          pricing: _pricesOf(workspaceId),
          lineFacts: (line) => _lineFacts(l10n, line),
          // the day each line is wanted by, locked while the order's own day is set
          lineFields: (i, line) => LineWantedField(
            key: ValueKey('order-line-$i-wanted-by'),
            line: line,
            fieldKey: 'order-line-$i-wanted-by-field',
            documentDay: doc.endDate,
            lockedReason: l10n.orderLineDateSetByOrder,
            locked: _form.busy,
            onChanged: _form.changed,
          ),
        ),
        // the fields of the header store, drawn from one list: a new header field is an entry there, not a layout
        OrderHeaderFields(
          key: const ValueKey('order-header-fields'),
          header: _form.header,
          locked: _form.busy,
          scope: (
            workspaceId: workspaceId,
            subjectId: doc.subject,
            orderId: _form.orderId,
            typeFixed: _form.typeFixed,
          ),
          onChanged: (header) {
            // a retail sale opens on the one-time customer's form, while nobody chose otherwise
            if (offersOneTime && header.type == OrderType.retail && !oneTime.touched && doc.subject == null) {
              oneTime.on = true;
            }
            _form.header = header;
            _edited(workspaceId);
          },
        ),
        if (!(LongTaskLayout.maybeOf(context)?.summaryBeside ?? false)) _summary(),
      ],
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
